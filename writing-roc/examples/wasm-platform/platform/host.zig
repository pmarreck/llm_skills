//! A minimal wasm32 host: Roc's runtime callbacks, a forwarding function for
//! each hosted math call, and the exchange buffer.

const std = @import("std");

const math = struct {
    extern "math" fn hypot(x: f64, y: f64) f64;
};

const embedder = struct {
    extern "env" fn ex_report(kind: u32, ptr: [*]const u8, len: usize) void;
};

// A hosted function the host never mentions compiles to a trap, so define
// each one, even when it only forwards to an import.
export fn ex_hypot(x: f64, y: f64) callconv(.c) f64 {
    return math.hypot(x, y);
}

const io_len = 8;
var io: [io_len]f64 = @splat(0);

export fn ex_io_ptr() callconv(.c) [*]f64 {
    return &io;
}

export fn ex_io_len() callconv(.c) u32 {
    return io_len;
}

export fn ex_io_get(index: u64) callconv(.c) f64 {
    if (index >= io_len) @trap();
    return io[@intCast(index)];
}

export fn ex_io_set(index: u64, value: f64) callconv(.c) void {
    if (index >= io_len) @trap();
    io[@intCast(index)] = value;
}

// roc_dealloc gets no length, so each block keeps it in a 16-byte header,
// which also satisfies every alignment Roc requests on wasm32.
const allocator = std.heap.wasm_allocator;
const header = 16;

fn block(ptr: *anyopaque) []align(16) u8 {
    const base: [*]align(16) u8 = @alignCast(@as([*]u8, @ptrCast(ptr)) - header);
    const len = std.mem.readInt(u32, base[0..4], .little);
    return base[0 .. len + header];
}

export fn roc_alloc(len: usize, alignment: usize) callconv(.c) *anyopaque {
    if (alignment > header) @trap();
    const memory = allocator.alignedAlloc(u8, .@"16", len + header) catch @trap();
    std.mem.writeInt(u32, memory[0..4], @intCast(len), .little);
    return memory.ptr + header;
}

export fn roc_dealloc(ptr: *anyopaque, alignment: usize) callconv(.c) void {
    _ = alignment;
    allocator.free(block(ptr));
}

export fn roc_realloc(ptr: *anyopaque, new_len: usize, alignment: usize) callconv(.c) *anyopaque {
    const old = block(ptr);
    const fresh: [*]u8 = @ptrCast(roc_alloc(new_len, alignment));
    const kept = @min(old.len - header, new_len);
    @memcpy(fresh[0..kept], old[header .. header + kept]);
    allocator.free(old);
    return fresh;
}

export fn roc_dbg(ptr: [*]const u8, len: usize) callconv(.c) void {
    embedder.ex_report(0, ptr, len);
}

export fn roc_expect_failed(ptr: [*]const u8, len: usize) callconv(.c) void {
    embedder.ex_report(1, ptr, len);
}

export fn roc_crashed(ptr: [*]const u8, len: usize) callconv(.c) void {
    embedder.ex_report(2, ptr, len);
    @trap();
}
