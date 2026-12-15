// unsafe, raw pointers and MMIO-style volatile access.
//
// Safe Ferrum is the default: the borrow checker and bounds checks
// protect every access.  But hardware does not speak in references --
// a device register is just an address you read and write.  That is
// what `unsafe` is for: a small, clearly marked block where you take
// responsibility yourself.  Keep it tiny and auditable.
//
// Here a plain array plays the role of a device with two registers,
// so the program can run anywhere.  On real hardware the address
// would come from a cast like:  unsafe { 0x1000_0000 as *mut i64 }

fn main() -> i64 {
    // Two fake device registers: [control, status].
    let mut device: [i64; 2] = [0, 0];

    // A raw pointer is just an address on a piece of paper.
    // Making the paper is safe; following it needs unsafe.
    let regs: *mut i64 = &raw mut device;

    unsafe {
        // Write the control register (offset 0), then read the
        // status register (offset 1) after setting it through
        // pointer arithmetic.  Volatile means: do it now, for real,
        // because a device may change the value behind your back.
        volatile_write(regs, 40);
        volatile_write(regs.add(1), 2);
        return volatile_read(regs) + volatile_read(regs.add(1));
    }
}
