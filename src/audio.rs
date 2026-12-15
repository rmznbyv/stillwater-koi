use std::ffi::c_void;
#[repr(C)]
#[derive(Clone, Copy)]
struct Stream {
    buffer: *mut c_void,
    processor: *mut c_void,
    rate: u32,
    bits: u32,
    channels: u32,
}
unsafe extern "C" {
    fn InitAudioDevice();
    fn IsAudioDeviceReady() -> bool;
    fn CloseAudioDevice();
    fn SetAudioStreamBufferSizeDefault(n: i32);
    fn LoadAudioStream(rate: u32, bits: u32, channels: u32) -> Stream;
    fn IsAudioStreamValid(s: Stream) -> bool;
    fn SetAudioStreamVolume(s: Stream, level: f32);
    fn PlayAudioStream(s: Stream);
    fn UnloadAudioStream(s: Stream);
    fn IsAudioStreamProcessed(s: Stream) -> bool;
    fn UpdateAudioStream(s: Stream, data: *const c_void, n: i32);
}
pub struct Ambience {
    stream: Stream,
    seed: u32,
    sample: u64,
    wind: f32,
    brook: f32,
}
impl Ambience {
    pub fn start(muted: bool) -> Option<Self> {
        unsafe {
            InitAudioDevice();
            if !IsAudioDeviceReady() {
                return None;
            }
            SetAudioStreamBufferSizeDefault(2048);
            let stream = LoadAudioStream(44100, 32, 1);
            if !IsAudioStreamValid(stream) {
                CloseAudioDevice();
                return None;
            }
            if muted {
                SetAudioStreamVolume(stream, 0.);
            }
            PlayAudioStream(stream);
            Some(Self {
                stream,
                seed: 821,
                sample: 0,
                wind: 0.,
                brook: 0.,
            })
        }
    }
    pub fn volume(&self, level: f32) {
        unsafe {
            SetAudioStreamVolume(self.stream, level.clamp(0., 1.));
        }
    }
    pub fn pump(&mut self, rain: f32, day: f32) {
        unsafe {
            for _ in 0..2 {
                if !IsAudioStreamProcessed(self.stream) {
                    break;
                }
                let mut samples = [0f32; 2048];
                for v in &mut samples {
                    let t = (self.sample % 44100000) as f32 / 44100.;
                    self.sample += 1;
                    self.seed = self.seed.wrapping_mul(1664525).wrapping_add(1013904223);
                    let n = self.seed as f32 / 2147483648. - 1.;
                    self.wind += 0.009 * (n - self.wind);
                    self.brook += 0.14 * (n - self.brook);
                    let chirp = t % 13.7;
                    let u = chirp % 0.29;
                    let bird = if chirp < 0.87 {
                        (u * (13800. + 4200. * u) + chirp.floor()).sin()
                            * (u * 10.833).sin().powi(4)
                    } else {
                        0.
                    };
                    let d = t % 0.79;
                    let drop = (d * (2550. + 11200. * d + 550. * (t * 1.5).sin())).sin()
                        * (-18. * d).exp();
                    *v = self.wind * (0.16 + 0.06 * (t * 0.7).sin())
                        + self.brook * (0.047 + rain * 0.098)
                        + n * rain * 0.026
                        + bird * day * 0.019
                        + drop * 0.034;
                }
                UpdateAudioStream(self.stream, samples.as_ptr().cast(), 2048);
            }
        }
    }
}
impl Drop for Ambience {
    fn drop(&mut self) {
        unsafe {
            UnloadAudioStream(self.stream);
            CloseAudioDevice();
        }
    }
}
