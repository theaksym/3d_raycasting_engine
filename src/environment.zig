const std = @import("std");
const utils = @import("utils");
const sdl = @import("sdl");
const vector = @import("vector.zig");
const raycasting = @import("raycasting.zig");

const Allocator = std.mem.Allocator;
const Buffer = utils.Buffer;
const Vec3f = vector.Vec3f;
const Vec2f = vector.Vec2f;
const Vec3i = vector.Vec3i;
const Vec2i = vector.Vec2i;
const Chunks = std.ArrayList(Chunk);

pub const Map = std.AutoHashMapUnmanaged(Vec3i, Block);

pub const TestMap = struct {
    const Self = @This();

    chunks: Chunks,
    to_remove: std.ArrayList(usize),

    chunk_width: usize,
    chunk_height: usize,
    chunk_length: usize,

    max_chunk_life: usize,

    pub fn init(chunk_width: usize, chunk_height: usize, chunk_length: usize, max_chunk_life: usize) Self {
        return .{
            .chunks = .empty,
            .to_remove = .empty,
            .chunk_width = chunk_width,
            .chunk_height = chunk_height,
            .chunk_length = chunk_length,
            .max_chunk_life = max_chunk_life,
        };
    }
    pub fn update(self: *Self, allocator: Allocator) !void {
        self.to_remove.clearRetainingCapacity();

        for (0..self.chunks.items.len) |i| {
            const chunk = &self.chunks.items[i];
            chunk.life += 1;
            std.debug.print("{}\n", .{chunk.life});

            if (chunk.life > self.max_chunk_life) {
                chunk.deinit(allocator);
                try self.to_remove.append(allocator, i);
                continue;
            }
        }

        self.chunks.orderedRemoveMany(self.to_remove.items);
    }
    pub fn blockAt(self: *Self, allocator: Allocator, pos: Vec3i) !*Block {
        for (self.chunks.items) |*chunk| {
            if (!chunk.contains(pos)) {
                continue;
            }

            const rel = vector.abs(chunk.pos - pos);
            return chunk.at(rel);
        }

        const chunk = try self.generateChunk(allocator, pos);
        return chunk.at(pos);
    }
    pub fn blockAtNoAlloc(self: *Self, pos: Vec3i) ?*Block {
        for (self.chunks.items) |*chunk| {
            if (!chunk.contains(pos)) {
                continue;
            }

            const rel = vector.abs(chunk.pos - pos);
            return chunk.at(rel);
        }

        // const chunk = &self.chunks.items[self.chunks.items.len - 1];

        // if (chunk.contains(pos)) {
        //     return chunk.at(pos);
        // }

        return null;
    }
    pub fn containsChunk(self: *Self, pos: Vec3i) bool {
        for (self.chunks.items) |*chunk| {
            if (vector.eq(chunk.pos, pos)) {
                return true;
            }
        }

        return false;
    }
    pub fn chunkAt(self: *Self, allocator: Allocator, pos: Vec3i) !*Chunk {
        for (self.chunks.items) |*chunk| {
            if (chunk.contains(pos)) {
                return chunk;
            }
        }

        const chunk = try self.generateChunk(allocator, pos);
        return chunk;
    }
    pub fn chunkAtNoAlloc(self: *Self, pos: Vec3i) ?*Chunk {
        for (self.chunks.items) |*chunk| {
            if (chunk.contains(pos)) {
                return chunk;
            }
        }

        return null;
    }
    pub fn generateChunk(self: *Self, allocator: Allocator, pos: Vec3i) !*Chunk {
        // will add world gen ofc
        // but for now just a template

        const chunk_size = Vec3i{ @intCast(self.chunk_width), @intCast(self.chunk_height), @intCast(self.chunk_length) };
        const chunk_size_f: Vec3f = @floatFromInt(chunk_size);
        const chunk_pos: Vec3i = @trunc(@floor(@as(Vec3f, @floatFromInt(pos)) / chunk_size_f) * chunk_size_f);

        if (self.chunkAtNoAlloc(chunk_pos)) |chunk| {
            return chunk;
        }

        std.debug.print("{}\n", .{chunk_pos});
        var chunk = try self.createChunk(allocator, chunk_pos);

        if (chunk.pos[1] == 0) {
            for (0..chunk.width) |x| {
                for (0..chunk.length) |z| {
                    const block = chunk.at(.{ @intCast(x), 0, @intCast(z) });
                    block.*.block_type = .Dirt;
                }
            }
        }

        return chunk;
    }
    pub fn createChunk(self: *Self, allocator: Allocator, pos: Vec3i) !*Chunk {
        const chunk = try Chunk.init(allocator, pos, self.chunk_width, self.chunk_height, self.chunk_length);
        try self.chunks.append(allocator, chunk);
        return &self.chunks.items[self.chunks.items.len - 1];
    }
    pub fn deinit(self: *Self, allocator: Allocator) void {
        for (self.chunks.items) |*chunk| {
            chunk.deinit(allocator);
        }

        self.chunks.deinit(allocator);
        self.to_remove.deinit(allocator);
    }
};
pub const Chunk = struct {
    const Self = @This();

    pos: Vec3i,

    width: usize,
    height: usize,
    length: usize,

    blocks: []Block,

    life: usize = 0,

    pub fn init(allocator: Allocator, pos: Vec3i, width: usize, height: usize, length: usize) !Self {
        var blocks = try allocator.alloc(Block, width * height * length);
        @memset(blocks[0..], .init(.Empty));

        return .{
            .pos = pos,

            .width = width,
            .height = height,
            .length = length,

            .blocks = blocks,
        };
    }
    pub fn contains(self: *Self, pos: Vec3i) bool {
        // self.life = 0;

        const min_x = self.pos[0];
        const max_x = self.pos[0] + @as(i32, @intCast(self.width));
        const min_y = self.pos[1];
        const max_y = self.pos[1] + @as(i32, @intCast(self.height));
        const min_z = self.pos[2];
        const max_z = self.pos[2] + @as(i32, @intCast(self.length));

        return pos[0] >= min_x and pos[0] < max_x and pos[1] >= min_y and pos[1] < max_y and pos[2] >= min_z and pos[2] < max_z;
    }
    pub fn at(self: *Self, pos: Vec3i) *Block {
        self.life = 0;

        const index = vector.vecToIdx(pos, self.width, self.height);
        return &self.blocks[index];
    }
    pub fn deinit(self: *Self, allocator: Allocator) void {
        allocator.free(self.blocks);
    }
};

pub const BlockType = enum {
    Empty,
    Dirt,

    pub fn textureId(self: BlockType) ?usize {
        if (self == .Empty) {
            return null;
        }

        return @intFromEnum(self) - 1;
    }
};

pub const Block = struct {
    block_type: BlockType,

    pub fn init(block_type: BlockType) Block {
        return .{
            .block_type = block_type,
        };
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
    pos: Vec3f,
    width: usize,
    height: usize,
    texture_id: usize,

    pub fn init(pos: Vec3f, width: usize, height: usize, texture_id: usize) Sprite {
        return .{
            .pos = pos,
            .width = width,
            .height = height,
            .texture_id = texture_id,
        };
    }
};

pub const Sprites = std.ArrayList(Sprite);
