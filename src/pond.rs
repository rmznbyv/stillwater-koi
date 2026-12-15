use std::f32::consts::TAU;

pub const WIDTH: usize = 1250;
pub const HEIGHT: usize = 900;
pub const W: usize = 500;
pub const H: usize = 360;
const WATER_WIDTH: f32 = (W * 2) as f32;
const WATER_HEIGHT: f32 = (H * 2) as f32;
// Leave room for the full body to exit before bringing a fish in from the opposite side.
const FISH_MARGIN: f32 = 300.;
fn phase(time: f64, rate: f64) -> f32 {
    (time * rate).rem_euclid(std::f64::consts::TAU) as f32
}

#[derive(Clone, Copy)]
pub struct Point {
    pub x: f32,
    pub y: f32,
}

impl Point {
    pub const fn new(x: f32, y: f32) -> Self {
        Self { x, y }
    }

    pub fn distance(self, other: Self) -> f32 {
        (self.x - other.x).hypot(self.y - other.y)
    }
}

type Color = [f32; 3];

fn mix(a: Color, b: Color, t: f32) -> Color {
    std::array::from_fn(|i| a[i] + (b[i] - a[i]) * t.clamp(0.0, 1.0))
}

fn noise(x: u32, y: u32) -> f32 {
    let mut n = x.wrapping_mul(0x27d4eb2d) ^ y.wrapping_mul(0x165667b1);
    n ^= n >> 15;
    n = n.wrapping_mul(0x85ebca6b);
    ((n ^ (n >> 13)) & 65535) as f32 / 65535.0
}

#[derive(Clone, Copy)]
pub struct Ripple {
    pub center: Point,
    pub born: f64,
}

struct Fish {
    trail: [Point; 16],
    angle: f32,
    speed: f32,
    beat: f32,
    spine: [Point; 16],
    length: f32,
    kind: usize,
    min: Point,
    max: Point,
    depth: f32,
}

impl Fish {
    fn new(kind: usize) -> Self {
        let (x, y, angle, length) = [
            (408., 362., -2.0_f32, 224.),
            (640., 443., -1.1, 158.),
            (539., 177., 0.39, 128.),
        ][kind % 3];
        let (x, y, length) = if kind < 3 {
            (x, y, length)
        } else {
            (
                130. + 740. * noise(kind as u32, 41),
                100. + 520. * noise(kind as u32, 84),
                72. + 58. * noise(kind as u32, 91),
            )
        };
        let spine = std::array::from_fn(|i| {
            Point::new(
                x - angle.cos() * length * i as f32 / 15.,
                y - angle.sin() * length * i as f32 / 15.,
            )
        });
        Self {
            spine,
            trail: spine,
            length,
            kind,
            min: spine[0],
            max: spine[0],
            depth: 1.,
            angle,
            speed: 50.,
            beat: kind as f32,
        }
    }
    fn shift_view(&mut self, shift: Point) {
        let head = self.trail[0];
        let wrap = |pos: f32, extent: f32| {
            if (-FISH_MARGIN..extent + FISH_MARGIN).contains(&pos) {
                pos
            } else {
                (pos + FISH_MARGIN).rem_euclid(extent + 2. * FISH_MARGIN) - FISH_MARGIN
            }
        };
        let dx = wrap(head.x - shift.x, WATER_WIDTH) - head.x;
        let dy = wrap(head.y - shift.y, WATER_HEIGHT) - head.y;
        for p in self
            .trail
            .iter_mut()
            .chain(&mut self.spine)
            .chain([&mut self.min, &mut self.max])
        {
            p.x += dx;
            p.y += dy;
        }
    }
    fn swim_depth(&self, time: f32) -> f32 {
        0.96 - 0.44 * (0.5 + 0.5 * (time * 0.35 + self.kind as f32 * 2. - 1.5).sin()).powi(4)
    }

    fn swim(&mut self, t: f32, dt: f32, heads: &[Point], food: Option<Point>) {
        let k = self.kind as f32;
        let p = self.trail[0];
        let a = t * (0.19 + (k % 5.) * 0.025) + k * 2.1 + 2.;
        let mut target = food.unwrap_or(Point::new(
            500. + 306. * a.cos() + 66. * (a * 2.3).sin(),
            360. + 222. * a.sin() + 48. * (a * 1.7).cos(),
        ));
        if food.is_none() && self.kind > 0 && (t * 0.16).sin() > 0.68 {
            target = heads[0];
        }
        let dist = p.distance(target);
        let mut dx = (target.x - p.x) / dist.max(1.);
        let mut dy = (target.y - p.y) / dist.max(1.);
        for (j, h) in heads.iter().enumerate() {
            if j != self.kind {
                let d = p.distance(*h).max(1.);
                let push = (1. - d / if food.is_some() { 58. } else { 126. }).max(0.) * 2.7 / d;
                dx += (p.x - h.x) * push;
                dy += (p.y - h.y) * push;
            }
        }
        if food.is_none() {
            dx += ((88. - p.x).max(0.) - (p.x - 912.).max(0.)) * 0.055;
            dy += ((86. - p.y).max(0.) - (p.y - 634.).max(0.)) * 0.055;
        }
        let turn = (dy.atan2(dx) - self.angle + TAU / 2.).rem_euclid(TAU) - TAU / 2.;
        self.angle += turn.clamp(-dt * 2.65, dt * 2.65);
        let speed = if food.is_some() {
            (dist * 1.35).clamp(8., 155.) / (1. + turn.abs() * 0.75)
        } else {
            51. + 25. * (t * 0.66 + k * 4.).sin() + 19. * (t * 0.31 + k).cos()
        };
        self.speed += (speed - self.speed) * dt * 2.;
        self.beat += dt * (1.3 + self.speed * 0.031);
        self.depth = self.swim_depth(t);
        self.trail[0] = Point::new(
            (p.x + dt * self.speed * self.angle.cos())
                .clamp(-FISH_MARGIN, WATER_WIDTH + FISH_MARGIN),
            (p.y + dt * self.speed * self.angle.sin())
                .clamp(-FISH_MARGIN, WATER_HEIGHT + FISH_MARGIN),
        );
        self.spine[0] = self.trail[0];
        self.min = self.spine[0];
        self.max = self.min;
        for i in 1..16 {
            let u = i as f32 / 15.;
            let prev = self.trail[i - 1];
            let old = self.trail[i];
            let d = prev.distance(old).max(0.001);
            let (x, y) = ((old.x - prev.x) / d, (old.y - prev.y) / d);
            let v = Point::new(
                prev.x + x * self.length / 15.,
                prev.y + y * self.length / 15.,
            );
            self.trail[i] = v;
            let sway =
                self.length * u * u * (0.056 + self.speed * 0.00054) * (self.beat - u * 6.3).sin();
            let q = Point::new(v.x - y * sway, v.y + x * sway);
            self.spine[i] = q;
            self.min.x = self.min.x.min(q.x);
            self.min.y = self.min.y.min(q.y);
            self.max.x = self.max.x.max(q.x);
            self.max.y = self.max.y.max(q.y);
        }
    }
    fn sample(&self, p: Point, water: Color, shimmer: f32, grain: f32) -> Option<Color> {
        let margin = self.length * 0.21;
        if p.x < self.min.x - margin
            || p.x > self.max.x + margin
            || p.y < self.min.y - margin
            || p.y > self.max.y + margin
        {
            return None;
        }

        let mut nearest = f32::MAX;
        let mut u = 0.0;
        let mut v = 0.0;
        for (i, segment) in self.spine.windows(2).enumerate() {
            let a = segment[0];
            let dx = segment[1].x - a.x;
            let dy = segment[1].y - a.y;
            let px = p.x - a.x;
            let py = p.y - a.y;
            let projection = ((px * dx + py * dy) / (dx * dx + dy * dy)).clamp(0.0, 1.0);
            let distance = (px - dx * projection).powi(2) + (py - dy * projection).powi(2);
            if distance < nearest {
                nearest = distance;
                u = (i as f32 + projection) / 15.0;
                v = if dx * py - dy * px >= 0.0 { 1.0 } else { -1.0 };
            }
        }
        let distance = nearest.sqrt();
        v *= distance / self.length;
        let body_width = if u < 0.25 {
            0.032 + 0.09 * (u / 0.25).sqrt()
        } else {
            0.026 + 0.096 * ((0.80 - u) / 0.55).clamp(0.0, 1.0).powf(1.15)
        };
        let tail_width = 0.027 + (u - 0.78).max(0.0) * 0.50;
        let tail_end = 0.985 - (0.073 - v.abs()).max(0.0);
        let tail_edge = (u - 0.78).min(tail_end - u).min(tail_width - v.abs());
        let fin_shape =
            (u - 0.34 - 0.047 * (self.beat * 1.56 + v.signum()).sin() - 0.70 * (v.abs() - 0.10))
                .powi(2)
                / 0.011
                + (v.abs() - 0.125 - 0.021 * (self.beat * 1.56 + v.signum()).cos()).powi(2) / 0.005;
        let fin_coverage = ((1.0 - fin_shape) * 3.8).clamp(0.0, 1.0);
        let tail_coverage = (tail_edge * self.length / 3.0).clamp(0.0, 1.0);
        let fin_coverage = fin_coverage.max(tail_coverage);
        let mut color = water;
        if fin_coverage > 0.0 {
            let ray = (u * 32.0 + v.abs() * 152.0).cos().max(0.0).powi(3);
            color = mix(
                water,
                [191.0, 214.0, 180.0],
                fin_coverage * (0.33 + 0.19 * ray + shimmer * 0.17) * self.depth,
            );
        }
        let edge = (body_width - v.abs()).min(0.83 - u);
        let coverage = (edge * self.length / 2.8 + 0.5).clamp(0.0, 1.0);
        if coverage == 0.0 {
            return (fin_coverage > 0.0).then_some(color);
        }
        let spot = (u * 24.0 + v * 13.0).sin()
            + 0.64 * (u * 42.0 - v * 35.0).cos()
            + 0.5 * (u * 13.0 + v * 40.0).cos();
        let pearl = [239.0, 231.0, 202.0];
        let pigment = match self.kind % 3 {
            0 => mix(pearl, [249.0, 91.0, 47.0], (spot - 0.12) * 6.0),
            1 => mix(pearl, [49.0, 70.0, 83.0], (-spot - 0.15) * 5.0),
            _ => mix([230.0, 188.0, 108.0], [246.0, 140.0, 46.0], spot * 4.0),
        };
        let eye = ((u - 0.075) * 0.8).hypot(v.abs() - 0.055);
        let scales = ((u * 200.0 + (v * 123.0).cos()).cos() * (v * 126.0).cos()).max(0.0);
        let flank = (v.abs() / body_width).min(1.0);
        let gloss = (1.0 - ((v + 0.024) / body_width).abs()).max(0.0).powi(4);
        let pigment = mix(
            pigment,
            [255.0, 246.0, 218.0],
            scales * 0.11 + grain * 0.05 + gloss * (0.16 + shimmer * 0.20),
        );
        let pigment = mix(pigment, [20.0, 28.0, 26.0], (0.020 - eye) * 130.0);
        let depth = (1.0 - 0.38 * flank.powi(2) + shimmer * 0.10) * self.depth;
        Some(mix(color, pigment, coverage * depth))
    }
}

struct Lily {
    x: f32,
    y: f32,
    radius: f32,
    split: f32,
    flower: f32,
}

const LILIES: [Lily; 13] = [
    Lily {
        x: 809.0,
        y: 123.0,
        radius: 56.0,
        split: 1.2,
        flower: 0.0,
    },
    Lily {
        x: 903.0,
        y: 141.0,
        radius: 77.0,
        split: 0.74,
        flower: 37.0,
    },
    Lily {
        x: 971.0,
        y: 257.0,
        radius: 64.0,
        split: 2.25,
        flower: 0.0,
    },
    Lily {
        x: 805.0,
        y: 225.0,
        radius: 35.0,
        split: 0.1,
        flower: 21.0,
    },
    Lily {
        x: 912.0,
        y: 320.0,
        radius: 39.0,
        split: 3.4,
        flower: 0.0,
    },
    Lily {
        x: 1010.0,
        y: 370.0,
        radius: 53.0,
        split: 2.5,
        flower: 0.0,
    },
    Lily {
        x: 99.0,
        y: 520.0,
        radius: 75.0,
        split: 0.10,
        flower: 34.0,
    },
    Lily {
        x: 23.0,
        y: 618.0,
        radius: 58.0,
        split: 5.8,
        flower: 0.0,
    },
    Lily {
        x: 176.0,
        y: 621.0,
        radius: 52.0,
        split: 4.1,
        flower: 0.0,
    },
    Lily {
        x: 111.0,
        y: 678.0,
        radius: 26.0,
        split: 4.9,
        flower: 15.0,
    },
    Lily {
        x: 805.0,
        y: 679.0,
        radius: 42.0,
        split: 4.25,
        flower: 0.0,
    },
    Lily {
        x: 899.0,
        y: 643.0,
        radius: 59.0,
        split: 3.2,
        flower: 24.0,
    },
    Lily {
        x: 1005.0,
        y: 670.0,
        radius: 62.0,
        split: 4.0,
        flower: 0.0,
    },
];

impl Lily {
    fn sample(&self, p: Point, sway: [f32; 3], color: Color, grain: f32) -> (Color, f32) {
        let dx = p.x - self.x - 3.4 * (sway[0] + self.split).sin();
        let dy = p.y - self.y - 2.5 * (sway[1] + self.split).cos();
        let r = self.radius;
        if dx.abs() > r + 14.0 || dy.abs() > r + 14.0 {
            return (color, 0.0);
        }
        let d = dx.hypot(dy) / r;
        let angle = dy.atan2(dx);
        let a = (angle - 0.14 * (sway[0] + self.split).sin() - self.split + TAU).rem_euclid(TAU);
        let rim = 0.986 + 0.035 * (angle * 5.0 + self.split).sin() + 0.028 * (angle * 9.0).cos();
        let shadow = ((dx - 5.0).hypot(dy - 9.0) / r - 0.90).max(0.0);
        let mut color = mix(color, [4.0, 17.0, 22.0], 0.47 * (1.0 - 4.5 * shadow));
        let mut size: f32 = 0.0;
        let cut = a.min(TAU - a) - 0.25 * d - 0.075;
        let coverage = ((rim - d).min(cut * d) * r / 2.4 + 0.5).clamp(0.0, 1.0);
        if coverage > 0.0 {
            let vein = (a * 5.5 + d * 1.35).sin().abs() < (0.28 - d * 0.14);
            let forks = ((a * 11.0 - d * 8.0).sin().abs() < 0.17) && d > 0.4;
            let light = 0.39
                + 0.18 * (angle + 2.25).cos()
                + 0.19 * grain
                + if vein {
                    0.27
                } else if forks {
                    0.12
                } else {
                    0.0
                }
                + if d > rim - 0.052 { 0.18 } else { 0.0 };
            let leaf = mix([19.0, 71.0, 55.0], [166.0, 204.0, 114.0], light);
            color = mix(color, leaf, coverage);
            size = 0.88 * coverage;
        }
        if self.flower > 0.0 {
            let x = dx + r * 0.16;
            let y = dy + r * 0.26;
            let d = x.hypot(y) / (self.flower * (0.36 + 0.64 * sway[2]));
            let a = y.atan2(x) + self.split;
            let petals = (a * 6.0).cos().abs();
            let outer = 0.56 + 0.44 * petals.powi(2);
            let inner = 0.47 + 0.21 * (a * 5.0 + 0.95).cos().abs().powi(2);
            if d < outer {
                color = mix(
                    [99.0, 42.0, 67.0],
                    [222.0, 124.0, 147.0],
                    d * 0.51 + grain * 0.18 + petals * 0.23,
                );
                size = 0.94;
            }
            if d < inner {
                color = mix(
                    [163.0, 65.0, 97.0],
                    [255.0, 174.0, 168.0],
                    d * 0.72 + grain * 0.16 + (a * 5.0 + 0.95).cos().abs() * 0.28,
                );
                size = 0.99;
            }
            if d < 0.21 {
                color = mix(
                    [189.0, 116.0, 46.0],
                    [255.0, 223.0, 140.0],
                    0.36 + grain * 0.61,
                );
                size = 1.0;
            }
        }
        (color, size)
    }
}

struct Branch {
    root: f32,
    reach: f32,
    bend: f32,
    seed: f32,
}

impl Branch {
    fn sample(&self, p: Point, wind: f32, grain: f32, breeze: f32) -> Option<Color> {
        let u = p.y / self.reach;
        if u > 1.0 || (p.x - self.root).abs() > self.bend.abs() + 23.0 {
            return None;
        }
        let middle = self.root
            + self.bend * u.powi(2)
            + 7.0
                * breeze
                * u
                * (wind + self.seed * 5.0 + 0.45 * (wind * 1.7 + self.seed).sin()).sin()
            + 2.6 * (u * 8.0 + self.seed).sin();
        let dx = p.x - middle;
        let period = 19.0 + self.seed * 4.0;
        let offset = p.y + self.seed * 17.0;
        let side = if ((offset / period).floor() as i32) % 2 == 0 {
            1.0
        } else {
            -1.0
        };
        let pivot = dx * side;
        let along = offset.rem_euclid(period) - period / 2.0;
        let leaf =
            ((pivot - 7.0) / (8.0 - 2.8 * u)).powi(2) + ((along + pivot * 0.72) / 4.4).powi(2);
        if dx.abs() < 1.55 || leaf < 1.0 {
            return Some(mix(
                [27.0, 67.0, 52.0],
                [170.0, 189.0, 96.0],
                0.30 + 0.50 * grain + 0.18 * u - 0.17 * self.seed,
            ));
        }
        None
    }
}

// One motion vector followed by 16 spine points, matching PondFish in Metal.
pub type FishGeometry = [[f32; 4]; 17];

// The upper atlas holds submerged fish, the lower atlas floating foliage.
pub struct Pond {
    fish: Vec<Fish>,
    branches: [Branch; 21],
    pub food: Option<Point>,
    pub rings: Vec<Ripple>,
    pub time: f64,
    fed: f64,
}
impl Pond {
    pub fn new() -> Self {
        let branches = std::array::from_fn(|i| {
            let seed = noise(i as u32, 81);
            let right = i >= 15;
            let root = if right {
                830. + (i - 15) as f32 * 33.
            } else {
                i as f32 * 23.5 - 30.
            };
            let reach = if right {
                44. + seed * 117.
            } else {
                56. + seed * (378. - i as f32 * 14.)
            };
            Branch {
                root,
                reach,
                bend: 12. + (seed - 0.45) * 62.,
                seed,
            }
        });
        Self {
            branches,
            fish: (0..3).map(Fish::new).collect(),
            food: None,
            rings: vec![],
            time: 0.,
            fed: 0.,
        }
    }
    pub fn resize(&mut self, count: usize) {
        self.fish.resize_with(count.clamp(1, 30), || Fish::new(0));
        for (i, f) in self.fish.iter_mut().enumerate() {
            if f.kind != i {
                *f = Fish::new(i)
            }
        }
    }
    pub fn fish_geometry(&self, output: &mut [FishGeometry; 30]) -> usize {
        for (fish, row) in self.fish.iter().zip(output) {
            let length = fish.length * 0.01;
            let time = phase(self.time, 0.35) / 0.35;
            let head = fish.spine[0];
            let shoulder = fish.spine[3];
            let middle = fish.spine[6];
            let front = Point::new(head.x - shoulder.x, head.y - shoulder.y);
            let rear = Point::new(shoulder.x - middle.x, shoulder.y - middle.y);
            let turn =
                (rear.x * front.y - rear.y * front.x).atan2(rear.x * front.x + rear.y * front.y);
            let bank = (turn * 0.7).clamp(-0.42, 0.42);
            row[0] = [length, fish.beat, fish.speed, bank];
            for (index, (point, vertex)) in fish.spine.iter().zip(&mut row[1..]).enumerate() {
                // Depth changes reach the tail after the head has started to pitch.
                let u = index as f32 / 15.;
                let depth = fish.swim_depth(time - u * 0.82);
                *vertex = [
                    (point.x - WATER_WIDTH * 0.5) * 0.01,
                    -1.65 + 0.91 * depth,
                    (point.y - WATER_HEIGHT * 0.5) * 0.01,
                    0.,
                ];
            }
        }
        self.fish.len()
    }
    pub fn save(&self) -> Vec<f64> {
        let mut v = vec![self.time];
        for f in &self.fish {
            v.extend([f.angle as f64, f.speed as f64, f.beat as f64]);
            for p in f.trail {
                v.extend([p.x as f64, p.y as f64]);
            }
        }
        v
    }
    pub fn restore(&mut self, v: &[f64]) {
        if v.len() != 1 + self.fish.len() * 35 || v.iter().any(|n| !n.is_finite() || n.abs() > 1e9)
        {
            return;
        }
        self.time = v[0];
        for (f, row) in self.fish.iter_mut().zip(v[1..].as_chunks::<35>().0) {
            f.angle = row[0] as f32;
            f.speed = row[1] as f32;
            f.beat = row[2] as f32;
            for (p, xy) in f.trail.iter_mut().zip(row[3..].as_chunks::<2>().0) {
                *p = Point::new(xy[0] as f32, xy[1] as f32);
            }
        }
        self.step(0.);
    }
    // Bow and stern pressure, with two outward moving arms along the spine.
    pub fn forces(&self, field: &mut [f32], since: f64) {
        field.fill(0.);
        let mut inject = |p: Point, r: i32, force: f32| {
            let margin = 2. * (r + 1) as f32;
            if !(-margin..WATER_WIDTH + margin).contains(&p.x)
                || !(-margin..WATER_HEIGHT + margin).contains(&p.y)
            {
                return;
            }
            let x = (p.x * 0.5) as i32;
            let y = (p.y * 0.5) as i32;
            for j in -r..=r {
                for i in -r..=r {
                    if (0..W as i32).contains(&(x + i)) && (0..H as i32).contains(&(y + j)) {
                        let weight = (1. - (i * i + j * j) as f32 / (r * r) as f32).max(0.);
                        field[(y + j) as usize * W + (x + i) as usize] += force * weight * weight;
                    }
                }
            }
        };
        for b in &self.rings {
            if b.born >= since {
                inject(
                    b.center,
                    6,
                    if self.food.is_some_and(|p| p.distance(b.center) < 1.) {
                        2.4
                    } else {
                        0.82
                    },
                );
            }
        }
        for f in &self.fish {
            let a = f.depth * f.speed / 100.;
            inject(f.spine[0], 4, 0.075 * a);
            inject(f.spine[15], 3, -0.12 * a);
            for i in 1..9 {
                let p = f.trail[i];
                let q = f.trail[i - 1];
                for side in [-1., 1.] {
                    let s = side * (0.75 + i as f32 * 0.23);
                    inject(
                        Point::new(p.x + s * (p.y - q.y), p.y - s * (p.x - q.x)),
                        3,
                        a * 0.046 * (1. - i as f32 / 10.),
                    );
                }
            }
        }
    }
    pub fn touch(&mut self, p: Point, feed: bool) {
        if feed {
            self.food = Some(p);
            self.fed = self.time;
        }
        if self.rings.len() >= 10 {
            self.rings.remove(0);
        }
        self.rings.push(Ripple {
            center: p,
            born: self.time,
        });
    }
    pub fn shift_view(&mut self, shift: Point) {
        let slide = |p: Point| Point::new(p.x - shift.x, p.y - shift.y);
        for fish in &mut self.fish {
            fish.shift_view(shift);
        }
        self.food = self.food.map(slide);
        for ring in &mut self.rings {
            ring.center = slide(ring.center);
        }
    }
    pub fn step(&mut self, dt: f32) {
        self.time += dt as f64;
        let heads: Vec<_> = self.fish.iter().map(|f| f.trail[0]).collect();
        if let Some(p) = self.food {
            let age = self.time - self.fed;
            if age > 13. || (age > 3. && heads.iter().any(|h| p.distance(*h) < 42.)) {
                self.food = None;
            }
        }
        let visible_food = self
            .food
            .filter(|p| (0.0..WATER_WIDTH).contains(&p.x) && (0.0..WATER_HEIGHT).contains(&p.y));
        for f in &mut self.fish {
            f.swim(self.time as f32, dt, &heads, visible_food)
        }
        self.rings.retain(|r| self.time - r.born < 2.7);
    }
    pub fn render(&self, pixels: &mut [u8], day: f32, breeze: f32, view: [f64; 2]) {
        let t = self.time;
        let sway = [phase(t, 0.77), phase(t, 0.91), day];
        let wind = phase(t, 0.98);
        pixels.fill(0);
        let (fish, plants) = pixels.split_at_mut(W * H * 4);
        std::thread::scope(|pool| {
            for (index, band) in fish.chunks_mut(W * 4 * 90).enumerate() {
                pool.spawn(move || {
                    let from = index * 90;
                    for f in &self.fish {
                        let m = f.length * 0.23;
                        let water_tint = ((0.96 - f.depth) / 0.44).clamp(0., 1.) * 0.58;
                        for y in from.max(((f.min.y - m) * 0.5) as usize)
                            ..(from + 90).min(((f.max.y + m) * 0.5) as usize)
                        {
                            for x in ((f.min.x - m) * 0.5) as usize
                                ..W.min(((f.max.x + m) * 0.5) as usize)
                            {
                                let p = Point::new(x as f32 * 2., y as f32 * 2.);
                                if let Some(c) =
                                    f.sample(p, [0.; 3], 0.35, noise(x as u32, y as u32))
                                {
                                    let alpha = (c[0].max(c[1]).max(c[2]) / 174.)
                                        .clamp(0.38, 1.)
                                        .min(f.depth);
                                    let pigment =
                                        mix(c.map(|v| v / alpha), [31., 87., 93.], water_tint);
                                    put(band, x, y - from, pigment, alpha);
                                }
                            }
                        }
                    }
                });
            }
            let mut draw_lily = |lily: &Lily, world: [f64; 2]| {
                let local = Lily {
                    x: 0.,
                    y: 0.,
                    ..*lily
                };
                let cx = world[0] - view[0];
                let cy = world[1] - view[1];
                let margin = f64::from(local.radius + 14.);
                let left = ((cx - margin) * 0.5).floor() as usize;
                let top = ((cy - margin) * 0.5).floor() as usize;
                let right = (((cx + margin) * 0.5).ceil() as usize).min(W);
                let bottom = (((cy + margin) * 0.5).ceil() as usize).min(H);
                for y in top..bottom {
                    for x in left..right {
                        let p = Point::new(
                            (view[0] + x as f64 * 2. - world[0]) as f32,
                            (view[1] + y as f64 * 2. - world[1]) as f32,
                        );
                        let grain = noise(
                            (view[0] as i64 / 2 + x as i64) as u32,
                            (view[1] as i64 / 2 + y as i64) as u32,
                        );
                        let (c, a) = local.sample(p, sway, [0.; 3], grain);
                        if a > 0. {
                            put(plants, x, y, c, 1.);
                        }
                    }
                }
            };
            for lily in &LILIES {
                draw_lily(lily, [f64::from(lily.x), f64::from(lily.y)]);
            }
            // Generate by world cell, including a margin for leaves crossing the view edge.
            const CELL: f64 = 240.;
            let cells = |start: f64, length: f64| {
                (((start - 90.) / CELL).floor() as i64)
                    ..=(((start + length + 90.) / CELL).floor() as i64)
            };
            for j in cells(view[1], 720.) {
                for i in cells(view[0], 1000.) {
                    let x = i as u32;
                    let y = j as u32;
                    let density = noise((i.div_euclid(3)) as u32, (j.div_euclid(3)) as u32);
                    if noise(x, y) > 0.28 + 0.55 * density {
                        continue;
                    }
                    let world = [
                        (i as f64 + f64::from(noise(x.wrapping_add(71), y))) * CELL,
                        (j as f64 + f64::from(noise(x, y.wrapping_add(97)))) * CELL,
                    ];
                    if (-85.0..1085.).contains(&world[0]) && (-85.0..805.).contains(&world[1]) {
                        continue;
                    }
                    let seed = noise(x.wrapping_add(13), y.wrapping_sub(47));
                    let lily = Lily {
                        x: 0.,
                        y: 0.,
                        radius: 25. + seed * 42.,
                        split: seed * std::f32::consts::TAU,
                        flower: if seed > 0.59 { 14. + seed * 16. } else { 0. },
                    };
                    draw_lily(&lily, world);
                }
            }
            let top = (-view[1] * 0.5) as usize;
            let bottom = ((436. - view[1]) * 0.5) as usize;
            let left = ((-125. - view[0]) * 0.5) as usize;
            let right = ((1150. - view[0]) * 0.5) as usize;
            for y in top..bottom.min(H) {
                for x in left..right.min(W) {
                    let p = Point::new(
                        (view[0] + x as f64 * 2.) as f32,
                        (view[1] + y as f64 * 2.) as f32,
                    );
                    let grain = noise((p.x * 0.5) as i64 as u32, (p.y * 0.5) as u32);
                    for b in &self.branches {
                        if let Some(c) = b.sample(p, wind, grain, breeze) {
                            put(plants, x, y, c, 1.);
                            break;
                        }
                    }
                }
            }
        });
    }
}
fn put(buf: &mut [u8], x: usize, y: usize, c: Color, a: f32) {
    let i = (y * W + x) * 4;
    buf[i..i + 4].copy_from_slice(&[c[0] as u8, c[1] as u8, c[2] as u8, (255. * a) as u8]);
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn panning_moves_fish_food_and_rings_with_the_water() {
        let mut pond = Pond::new();
        pond.step(0.);
        let mut before = [[[0.; 4]; 17]; 30];
        assert_eq!(pond.fish_geometry(&mut before), 3);
        pond.touch(Point::new(30., 60.), true);
        let head = pond.fish[0].trail[0];
        let tail = pond.fish[0].spine[15];
        pond.shift_view(Point::new(80., -40.));
        let mut after = [[[0.; 4]; 17]; 30];
        assert_eq!(pond.fish_geometry(&mut after), 3);
        for (previous, current) in before.iter().zip(&after).take(3) {
            for (a, b) in previous[1..].iter().zip(&current[1..]) {
                assert!((b[0] - (a[0] - 0.8)).abs() < 0.001);
                assert_eq!(a[1], b[1]);
                assert!((b[2] - (a[2] + 0.4)).abs() < 0.001);
            }
        }
        assert!(pond.fish[0].trail[0].distance(Point::new(head.x - 80., head.y + 40.)) < 0.001);
        assert!(pond.fish[0].spine[15].distance(Point::new(tail.x - 80., tail.y + 40.)) < 0.001);
        assert!(pond.food.unwrap().distance(Point::new(-50., 100.)) < 0.001);
        assert!(pond.rings[0].center.distance(Point::new(-50., 100.)) < 0.001);
        pond.shift_view(Point::new(-80., 40.));
        assert!(pond.food.unwrap().distance(Point::new(30., 60.)) < 0.001);
    }

    #[test]
    fn foliage_stays_in_world_coordinates() {
        let pond = Pond::new();
        let mut first = vec![0; W * H * 8];
        let mut shifted = vec![0; W * H * 8];
        pond.render(&mut first, 0.7, 1., [1520., -1300.]);
        pond.render(&mut shifted, 0.7, 1., [1640., -1300.]);
        let atlas_start = W * H * 4;
        let overlap = 60 * 4;
        assert!(
            shifted[atlas_start..]
                .as_chunks::<4>()
                .0
                .iter()
                .any(|p| p[3] > 0)
        );
        for y in 0..H {
            let start = atlas_start + y * W * 4;
            let end = start + W * 4;
            assert!(
                first[start + overlap..end] == shifted[start..end - overlap],
                "row {y}"
            );
        }
    }

    #[test]
    fn restore_school_and_wake() {
        let mut p = Pond::new();
        p.resize(31);
        for _ in 0..100 {
            p.step(1. / 60.);
        }
        let mut q = Pond::new();
        q.resize(30);
        q.restore(&p.save());
        assert_eq!(q.fish.len(), 30);
        for (a, b) in p.fish.iter().zip(q.fish.iter()) {
            assert!(a.trail[0].distance(b.trail[0]) < 0.001);
        }
        let mut field = vec![0.; W * H];
        q.forces(&mut field, 0.);
        assert!(field.iter().any(|v| *v > 0.) && field.iter().any(|v| *v < 0.));
        q.resize(0);
        assert_eq!(q.fish.len(), 1);
    }
    #[test]
    fn follow_food_and_expire() {
        for food in [
            Point::new(500., 370.),
            Point::new(6., 9.),
            Point::new(975., 682.),
        ] {
            let mut p = Pond::new();
            p.touch(food, true);
            let mut near = false;
            for _ in 0..840 {
                p.step(1. / 60.);
                near |= p.fish.iter().any(|f| f.spine[0].distance(food) < 42.);
            }
            assert!(near);
            assert!(p.food.is_none());
        }
    }
    #[test]
    fn bounded_rings_and_spines() {
        let mut p = Pond::new();
        for i in 0..6000 {
            if i < 100 {
                p.touch(Point::new(460., 400.), false);
            }
            p.step(1. / 60.);
            assert!(p.rings.len() <= 10);
            for f in &p.fish {
                for pair in f.trail.windows(2) {
                    assert!((pair[0].distance(pair[1]) - f.length / 15.).abs() < 0.01);
                }
            }
        }
        assert!(p.rings.iter().all(|r| p.time - r.born < 2.7));
    }
}
