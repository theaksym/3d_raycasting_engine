const std = @import("std");
const utils = @import("utils");
const sdl = @import("sdl");
const vector = @import("vector.zig");

const Allocator = std.mem.Allocator;
const Buffer = utils.Buffer;

pub const Map = std.AutoHashMapUnmanaged(
    vector.Vec3i,
    Block,
);

pub const Block = struct {
    texture_id: usize,

    pub fn init(texture_id: usize) Block {
        return .{ .texture_id = texture_id };
    }
};

pub const Side = enum {
    Left,
    Right,
    Back,
    Front,
    Bottom,
    Top,
};

pub const Textures = std.ArrayList(Buffer);

pub const Sprite = struct {
    pos: vector.Vec3f,
    width: usize,
    height: usize,
    texture_id: usize,
    display_directly: bool,

    pub fn init(pos: vector.Vec3f, width: usize, height: usize, texture_id: usize, display_directly: bool) Sprite {
        return .{
            .pos = pos,
            .width = width,
            .height = height,
            .texture_id = texture_id,
            .display_directly = display_directly,
        };
    }
};

pub const Sprites = std.ArrayList(Sprite);
