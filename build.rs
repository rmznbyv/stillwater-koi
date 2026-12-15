use std::{env, path::PathBuf};

fn main() {
    println!("cargo:rerun-if-env-changed=RAYLIB_LIB");
    println!("cargo:rerun-if-changed=src/desktop.m");
    println!("cargo:rerun-if-changed=src/renderer.h");
    let obj = PathBuf::from(env::var_os("OUT_DIR").unwrap()).join("desktop.o");
    assert!(
        std::process::Command::new("clang")
            .args(["-fobjc-arc", "-c", "src/desktop.m", "-o"])
            .arg(&obj)
            .status()
            .unwrap()
            .success()
    );
    println!("cargo:rustc-link-arg={}", obj.display());
    let lib = env::var_os("RAYLIB_LIB")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/opt/homebrew/opt/raylib/lib"));
    println!("cargo:rustc-link-arg={}", lib.join("libraylib.a").display());
    for framework in [
        "Cocoa",
        "Metal",
        "IOKit",
        "CoreVideo",
        "OpenGL",
        "CoreAudio",
        "AudioToolbox",
        "QuartzCore",
        "CoreFoundation",
        "CoreGraphics",
        "CoreServices",
    ] {
        println!("cargo:rustc-link-lib=framework={framework}");
    }
}
