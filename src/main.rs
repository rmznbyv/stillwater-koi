mod audio;
mod pond;
use pond::{FishGeometry, H, HEIGHT, Point, Pond, W, WIDTH};
use std::{
    ffi::{CString, c_char},
    io::{self, Write},
    time::{Duration, Instant},
};
#[repr(C)]
#[derive(Default)]
struct Settings {
    theme: i32,
    style: i32,
    weather: i32,
    count: i32,
    water: i32,
    light: i32,
    wind: i32,
    volume: i32,
    clock: i32,
    fps: i32,
    season: i32,
    night: i32,
    paused: i32,
    desktop: i32,
    press: i32,
    quit: i32,
    x: f32,
    y: f32,
    hour: f32,
    precip: f32,
    wind_now: f32,
    pan_x: f32,
    pan_y: f32,
    orbit_x: f32,
    tilt_y: f32,
    dragging: i32,
}
unsafe extern "C" {
    fn startGarden(code: *const c_char, mode: i32) -> bool;
    fn events(cfg: *mut Settings, test: i32);
    fn renderFrame(
        pixels: *const u8,
        forces: *const f32,
        params: *const f32,
        steps: i32,
        shift: *const f32,
        camera: *const f32,
        fish: *const f32,
        raw: *mut u8,
    ) -> bool;
    fn readFish(data: *mut f64, capacity: i32) -> i32;
    fn saveFish(data: *const f64, n: i32);
}
fn save(pond: &Pond) {
    let v = pond.save();
    unsafe {
        saveFish(v.as_ptr(), v.len() as i32);
    }
}
fn main() -> io::Result<()> {
    let mut args = std::env::args().skip(1);
    let mode = args.next().unwrap_or_default();
    let smoke = mode == "--smoke";
    let demo = mode == "--demo";
    let prototype_raw = mode == "--3d-raw";
    let raw = demo || mode == "--raw" || prototype_raw;
    let frames = if raw || smoke {
        args.next()
            .and_then(|s| s.parse().ok())
            .unwrap_or(if smoke {
                170
            } else if demo {
                420
            } else {
                1
            })
    } else {
        u32::MAX
    };
    let offset: f32 = args.next().and_then(|s| s.parse().ok()).unwrap_or(0.);
    let mut cfg = Settings {
        count: 5,
        water: 65,
        light: 70,
        wind: 50,
        style: args.next().and_then(|s| s.parse().ok()).unwrap_or(0),
        ..Default::default()
    };
    let code = CString::new(concat!(
        include_str!("garden.metal"),
        "\n",
        include_str!("prototype.metal")
    ))
    .unwrap();
    if !unsafe {
        startGarden(
            code.as_ptr(),
            if raw {
                2
            } else if smoke {
                1
            } else {
                0
            },
        )
    } {
        return Err(io::Error::other("Could not initialize Metal"));
    }
    let mut pond = Pond::new();
    if !raw {
        unsafe {
            events(&mut cfg, 0);
        }
    }
    pond.resize(cfg.count as usize);
    if !raw && !smoke {
        let mut v = [0.; 1051];
        let n = unsafe { readFish(v.as_mut_ptr(), 1051) };
        pond.restore(&v[..n as usize]);
    }
    pond.step(0.);
    for _ in 0..(offset.min(3600.) * 60.) as usize {
        pond.step(1. / 60.);
    }
    let mut atlas = vec![0; W * H * 8];
    let mut forces = vec![0.; W * H];
    let mut rgba = vec![0; WIDTH * HEIGHT * 4];
    let mut audio = None;
    let mut last = Instant::now();
    let start = last;
    let mut saved = last;
    let mut camera = [0.0_f64; 2];
    let mut view = [0.0_f64; 2];
    let mut cursor = Point::new(-1., -1.);
    let mut last_touch = -1.;
    let mut since = -1.;
    let mut fraction = 0.;
    let mut wet = 0f32;
    let mut moon = 0f32;
    let mut drawn = 0;
    let mut orbit = 0_f32;
    let mut tilt = 0_f32;
    let mut smoke_tilt = 0.;
    let mut fish_geometry: [FishGeometry; 30] = [[[0.; 4]; 17]; 30];
    for i in 0..frames {
        let now = Instant::now();
        let dt = if raw {
            1. / 30.
        } else {
            now.duration_since(last).as_secs_f32().min(0.066)
        };
        last = now;
        let mut shift = Point::new(0., 0.);
        if !raw {
            unsafe { events(&mut cfg, if smoke { i as i32 + 1 } else { 0 }) }
            if cfg.quit != 0 {
                break;
            }
            if smoke && i == 51 {
                assert_eq!(cfg.desktop, 1);
            }
            if smoke && i == 67 {
                assert_eq!(cfg.desktop, 0);
            }
            tilt = (tilt + cfg.tilt_y / 480.).clamp(0., 1.);
            if tilt < 0.0001 {
                tilt = 0.;
                orbit = 0.;
            } else {
                orbit -= cfg.orbit_x * 0.004;
            }
            camera[0] += f64::from(cfg.pan_x);
            camera[1] += f64::from(cfg.pan_y);
            // Move the view in whole water-grid cells so GPU ripples can be copied exactly.
            let next = camera.map(|n| (n * 0.5).round() * 2.);
            shift = Point::new((next[0] - view[0]) as f32, (next[1] - view[1]) as f32);
            view = next;
            if smoke {
                match i {
                    120 => assert!(
                        view[0] > 600. && cfg.press == 0,
                        "Drag should pan without feeding"
                    ),
                    123 => assert_eq!(view, [0., 0.], "Reverse drag should return to the start"),
                    126 => assert_eq!(cfg.press, 1, "Click should feed"),
                    130 => {
                        assert!((0.5..1.).contains(&tilt) && view == [0., 0.] && cfg.press == 0);
                        smoke_tilt = tilt;
                    }
                    133 => assert_eq!(tilt, smoke_tilt, "Released camera should hold its angle"),
                    134 => assert!(tilt < 0.001, "Reverse Shift drag should return to top view"),
                    _ => {}
                }
            }
            if shift.x != 0. || shift.y != 0. {
                pond.shift_view(shift);
                cursor.x = -1.;
            }
            let p = Point::new(cfg.x, cfg.y);
            if tilt == 0.
                && cfg.desktop == 0
                && (cfg.dragging == 0 || cfg.press != 0)
                && (0.0..1000.).contains(&p.x)
                && (0.0..720.).contains(&p.y)
            {
                if cfg.press != 0
                    || cfg.paused == 0
                        && cursor.x >= 0.
                        && p.distance(cursor) > 12.
                        && pond.time - last_touch > 0.1
                {
                    pond.touch(p, cfg.press != 0);
                    last_touch = pond.time;
                    cursor = p;
                }
                if cursor.x < 0. {
                    cursor = p;
                }
            } else {
                cursor.x = -1.;
            }
        }
        if demo {
            cfg.style = ((i * 7 / frames) % 7) as i32;
            cfg.theme = [0, 1, 3, 0, 4, 6, 1][cfg.style as usize];
            cfg.season = [0, 1, 2, 0, 3, 1, 1][cfg.style as usize];
            cfg.weather = if (60..175).contains(&i) { 2 } else { 1 };
            cfg.night = (cfg.style == 5) as i32;
        }
        if (smoke || demo) && i == 15 {
            pond.touch(Point::new(510., 370.), true);
        }
        pond.resize(cfg.count as usize);
        let mut steps = 0;
        if cfg.paused == 0 {
            fraction += dt * 60.;
            while fraction >= 1. {
                pond.step(1. / 60.);
                steps += 1;
                fraction -= 1.;
            }
        }
        if steps > 0 {
            pond.forces(&mut forces, since);
            since = pond.time;
        }
        let t = pond.time as f32;
        let cycle = if cfg.clock == 1 {
            ((cfg.hour - 6.) * std::f32::consts::TAU / 24.).sin()
        } else {
            (t * std::f32::consts::TAU / 96. + 0.17).sin()
        };
        let target = match cfg.weather {
            1 => 0.,
            2 => 1.,
            3 if cfg.precip >= 0. => cfg.precip,
            _ if prototype_raw => 0.85,
            _ => ((t * 0.053 - 1.).sin() * 2.3 - 1.12).clamp(0., 1.),
        };
        let blend = if i == 0 {
            1.
        } else if cfg.paused != 0 {
            0.
        } else {
            dt * 1.8
        };
        wet += (target - wet) * blend;
        moon += (cfg.night as f32 - moon) * blend;
        let day = (0.54 + cycle * 1.45).clamp(0., 1.) * (1. - moon);
        let gold = (if cfg.clock == 1 {
            (1. - (cycle - 0.19).abs() * 3.).max(0.)
        } else {
            ((cycle + 1.) * 0.5).powi(5)
        }) * (1. - moon);
        let wind = cfg.wind as f32 / 50.
            * if cfg.weather == 3 && cfg.precip >= 0. {
                0.2 + cfg.wind_now * 1.7
            } else {
                1.
            };
        if !raw && (cfg.volume > 0 || smoke) {
            if audio.is_none() {
                audio = audio::Ambience::start(smoke);
            }
            if let Some(a) = &mut audio {
                a.volume(if smoke { 0. } else { cfg.volume as f32 / 100. });
                a.pump(if cfg.season == 3 { 0. } else { wet }, day);
            }
        } else {
            audio = None;
        }
        if prototype_raw {
            let progress = i as f32 / frames.saturating_sub(1).max(1) as f32;
            tilt = ((progress - 0.18) / 0.64).clamp(0., 1.);
            orbit = tilt * 0.45;
        }
        let depth = if cfg.desktop == 0 { tilt } else { 0. };
        let fish_count = if depth > 0. {
            pond.fish_geometry(&mut fish_geometry)
        } else {
            0
        };
        let blend = (depth / 0.14).clamp(0., 1.);
        let view_3d = [
            depth,
            orbit,
            fish_count as f32,
            blend * blend * (3. - 2. * blend),
        ];
        pond.render(&mut atlas, day, wind, view);
        let food = pond.food.unwrap_or(Point::new(-1., -1.));
        let params = [
            t,
            day,
            gold,
            wet,
            cfg.season as f32,
            food.x,
            food.y,
            cfg.theme as f32,
            cfg.water as f32 / 65.,
            cfg.light as f32 / 70.,
            wind,
            cfg.style as f32,
            cfg.desktop as f32,
            view[0] as f32,
            view[1] as f32,
            f32::from(pond.food.is_some()),
        ];
        if !unsafe {
            renderFrame(
                atlas.as_ptr(),
                forces.as_ptr(),
                params.as_ptr(),
                steps,
                [shift.x * 0.5, shift.y * 0.5].as_ptr(),
                view_3d.as_ptr(),
                fish_geometry.as_ptr().cast(),
                if raw {
                    rgba.as_mut_ptr()
                } else {
                    std::ptr::null_mut()
                },
            )
        } {
            return Err(io::Error::other("Metal çizim hatası"));
        }
        if raw {
            io::stdout().lock().write_all(&rgba)?;
        } else {
            if !smoke && saved.elapsed().as_secs() >= 20 {
                save(&pond);
                saved = Instant::now();
            }
            let budget = Duration::from_secs_f64(1. / [30., 60., 120.][cfg.fps as usize]);
            if let Some(rest) = budget.checked_sub(now.elapsed()) {
                std::thread::sleep(rest);
            }
        }
        drawn += 1;
    }
    if smoke {
        eprintln!(
            "{} frames, {:.1} FPS, audio {}",
            drawn,
            drawn as f64 / start.elapsed().as_secs_f64(),
            audio.is_some()
        );
    }
    if !smoke && !raw {
        save(&pond);
    }
    Ok(())
}
