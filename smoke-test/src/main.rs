//! Smoke-test firmware for the RP2040 (Cortex-M0+).
//!
//! The program itself is meaningless; what matters is what building it
//! exercises: the thumbv6m-none-eabi standard library, a build script and
//! proc-macros compiled for the host, linking through flip-link, and a
//! non-empty `.bss` so that flip-link has something to move (the smoke test
//! checks that the initial stack pointer is no longer the end of RAM).

#![no_std]
#![no_main]

use core::sync::atomic::{AtomicU32, Ordering};

use cortex_m_rt::entry;
use panic_halt as _;

/// Second-stage boot loader for a W25Q flash. Without it at the very start of
/// the flash, the ROM refuses the program and shows the USB disk instead.
#[unsafe(link_section = ".boot2")]
#[used]
static BOOT2: [u8; 256] = rp2040_boot2::BOOT_LOADER_W25Q080;

/// Lives in `.bss`. ARMv6-M has no atomic read-modify-write instructions,
/// but plain atomic loads and stores are available and enough here.
static TICKS: AtomicU32 = AtomicU32::new(0);

/// Reset handler entry point: count forever.
#[entry]
fn main() -> ! {
    loop {
        let next = TICKS.load(Ordering::Relaxed).wrapping_add(1);
        TICKS.store(next, Ordering::Relaxed);
    }
}
