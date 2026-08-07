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

pub const Texture = struct {
    buffer: Buffer,

    pub fn init(path: [:0]const u8, allocator: Allocator) !Texture {
        const file = try sdl.image.loadFile(path);
        const pixels = file.getPixels().?;
        const buffer = try Buffer.init(allocator, file.getWidth(), file.getHeight());

        @memcpy(buffer.colors[0..], pixels[0..]);

        file.deinit();

        return .{
            .buffer = buffer,
        };
    }
    pub fn deinit(self: *const Texture, allocator: Allocator) void {
        self.buffer.deinit(allocator);
    }
    pub fn sample(self: *Texture, perc_x: f32, perc_y: f32, side: usize) [4]u8 {
        const one_width = self.buffer.width / 6;
        const one_x = @as(usize, @trunc(@as(f32, @floatFromInt(one_width - 1)) * perc_x));
        const one_y = @as(usize, @trunc(@as(f32, @floatFromInt(self.buffer.height - 1)) * perc_y));
        const offset = one_width * side;
        return self.buffer.getColor(one_x + offset, one_y).?;
    }
};

pub const Textures = std.ArrayList(Texture);
