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
const Vec3u = vector.Vec3u;
const Vec2u = vector.Vec2u;

pub const Map = struct {
    const Self = @This();

    size: usize,
    chunk: Chunk,
    blocks: []Block,

    max_depth: usize,

    pub fn init(allocator: Allocator, size: usize) !Self {
        const chunk = try Chunk.init(allocator, vector.zero_3u, @splat(size));
        const blocks = try allocator.alloc(Block, std.math.pow(usize, size, 3));
        @memset(blocks[0..], .init(.Empty));

        const max_depth: usize = @trunc(@sqrt(@as(f32, @floatFromInt(size))) + 1);

        return .{
            .size = size,
            .chunk = chunk,
            .blocks = blocks,

            .max_depth = max_depth,
        };
    }
    pub fn deinit(self: *Self, allocator: Allocator) void {
        self.chunk.deinit(allocator);

        allocator.free(self.blocks);
    }
    pub fn blockAt(self: *Self, pos: Vec3u) *Block {
        const index = vector.vecToIdx(pos, self.size, self.size);
        return &self.blocks[index];
    }
    pub fn chunkAt(self: *Self, pos: Vec3u) *Chunk {
        return self.chunk.at(pos);
    }
    pub fn chunkAtDepth(self: *Self, pos: Vec3u, depth: usize) *Chunk {
        var current: usize = 0;

        return self.chunk.atDepth(pos, &current, depth);
    }
    pub fn inBounds(self: *Self, pos: Vec3i) bool {
        return pos[0] >= 0 and pos[0] < self.size and
            pos[1] >= 0 and pos[1] < self.size and
            pos[2] >= 0 and pos[2] < self.size;
    }
    pub fn set(self: *Self, pos: Vec3u, block: Block) void {
        self.blockAt(pos).* = block;

        for (0..self.max_depth) |i| {
            self.chunkAtDepth(pos, i).empty = false;

            if (pos[0] < self.size + 1)
                self.chunkAtDepth(.{ pos[0] + 1, pos[1], pos[2] }, i).empty = false;

            if (pos[1] < self.size + 1)
                self.chunkAtDepth(.{ pos[0], pos[1] + 1, pos[2] }, i).empty = false;

            if (pos[2] < self.size + 1)
                self.chunkAtDepth(.{ pos[0], pos[1], pos[2] + 1 }, i).empty = false;
        }
    }
};
pub const Chunk = struct {
    const Self = @This();

    start: Vec3u,
    end: Vec3u,

    children: []Chunk,

    leaf: bool,
    empty: bool = true,

    max_depth: usize,

    pub fn init(allocator: Allocator, start: Vec3u, end: Vec3u) !Self {
        const children = try allocator.alloc(Self, 8);

        const size = end - start;
        const single = vector.eq_u(size, vector.one_3u);

        const max_depth: usize = @trunc(@sqrt(@as(f32, @floatFromInt(size[0]))) + 1);

        if (!single) {
            for (0..8) |i| {
                const pos = vector.idxToVec(i, 2, 2);

                const chunk_size = size / vector.two_3u;
                const chunk_start = start + pos * chunk_size;
                const chunk_end = chunk_start + chunk_size;

                const chunk = try Self.init(allocator, chunk_start, chunk_end);
                children[i] = chunk;
            }
        }

        return .{
            .start = start,
            .end = end,

            .children = children,
            .leaf = single,

            .max_depth = max_depth,
        };
    }
    pub fn deinit(self: *Self, allocator: Allocator) void {
        if (!self.leaf)
            for (self.children) |*child|
                child.deinit(allocator);

        allocator.free(self.children);
    }
    pub fn at(self: *Self, pos: Vec3u) *Self {
        switch (self.leaf) {
            true => return self,
            false => {
                const middle = (self.start + self.end) / vector.two_3u;

                var check_pos = vector.zero_3u;

                if (pos[0] >= middle[0])
                    check_pos[0] = 1;

                if (pos[1] >= middle[1])
                    check_pos[1] = 1;

                if (pos[2] >= middle[2])
                    check_pos[2] = 1;

                const index = vector.vecToIdx(check_pos, 2, 2);

                return &self.children[index];
            },
        }
    }
    pub fn atDepth(self: *Self, pos: Vec3u, current: *usize, depth: usize) *Self {
        current.* += 1;

        if (current.* > depth)
            return self;

        switch (self.leaf) {
            true => return self,
            false => {
                const middle = (self.start + self.end) / vector.two_3u;

                var check_pos = vector.zero_3u;

                if (pos[0] >= middle[0])
                    check_pos[0] = 1;

                if (pos[1] >= middle[1])
                    check_pos[1] = 1;

                if (pos[2] >= middle[2])
                    check_pos[2] = 1;

                const index = vector.vecToIdx(check_pos, 2, 2);

                return self.children[index].atDepth(pos, current, depth);
            },
        }
    }
    pub fn inBounds(self: *Self, pos: Vec3i) bool {
        return pos[0] >= self.start[0] and pos[0] < self.end[0] and
            pos[1] >= self.start[1] and pos[1] < self.end[1] and
            pos[2] >= self.start[2] and pos[2] < self.end[2];
    }
    pub fn getPos(self: *Self) Vec3u {
        return (self.start + self.end) / vector.two_3u;
    }
    pub fn getSize(self: *Self) Vec3u {
        return self.end - self.start;
    }
};
pub const BlockType = enum {
    const Self = @This();

    Empty,
    Dirt,

    pub fn textureId(self: Self) ?usize {
        if (self == .Empty)
            return null;

        return @intFromEnum(self) - 1;
    }
};

pub const Block = struct {
    const Self = @This();

    block_type: BlockType,

    pub fn init(block_type: BlockType) Self {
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
    const Self = @This();

    pos: Vec3f,
    width: usize,
    height: usize,
    texture_id: usize,

    pub fn init(pos: Vec3f, width: usize, height: usize, texture_id: usize) Self {
        return .{
            .pos = pos,
            .width = width,
            .height = height,
            .texture_id = texture_id,
        };
    }
};

pub const Sprites = std.ArrayList(Sprite);
