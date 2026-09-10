const std = @import("std");
const main = @import("main.zig");
const utils = @import("utils");
const sdl = @import("sdl");
const vector = @import("vector.zig");
const raycasting = @import("raycasting.zig");

const Allocator = std.mem.Allocator;
const App = main.App;
const Buffer = utils.Buffer;
const Vec3f = vector.Vec3f;
const Vec2f = vector.Vec2f;
const Vec3i = vector.Vec3i;
const Vec2i = vector.Vec2i;
const Vec3u = vector.Vec3u;
const Vec2u = vector.Vec2u;

pub const max_brightness: u8 = 10;
pub const world_gen_scale: f32 = 0.08;

pub const Map = struct {
    const Self = @This();

    size: usize,
    chunk: Chunk,
    blocks: []Block,

    max_depth: usize,

    dfs_stack: std.ArrayList(usize),
    lights: std.AutoArrayHashMapUnmanaged(Vec3u, void),

    pub fn init(allocator: Allocator, size: usize) !Self {
        const chunk = try Chunk.init(allocator, vector.zero_3u, @splat(size));
        const blocks = try allocator.alloc(Block, std.math.pow(usize, size, 3));
        @memset(blocks[0..], .init(.Empty));

        const max_depth: usize = @trunc(@sqrt(@as(f32, @floatFromInt(size))) + 1);

        const dfs_stack = try std.ArrayList(usize).initCapacity(allocator, blocks.len);
        var lights = std.AutoArrayHashMapUnmanaged(Vec3u, void).empty;

        try lights.ensureTotalCapacity(allocator, blocks.len);

        return .{
            .size = size,
            .chunk = chunk,
            .blocks = blocks,

            .max_depth = max_depth,

            .dfs_stack = dfs_stack,
            .lights = lights,
        };
    }
    pub fn deinit(self: *Self, allocator: Allocator) void {
        self.chunk.deinit(allocator);

        allocator.free(self.blocks);

        self.dfs_stack.deinit(allocator);
        self.lights.deinit(allocator);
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
    pub fn set(self: *Self, pos: Vec3u, new_block: Block) void {
        self.blockAt(pos).* = new_block;

        for (0..self.max_depth) |i| {
            self.chunkAtDepth(pos, i).empty = false;

            if (pos[0] < self.size + 1)
                self.chunkAtDepth(.{ pos[0] + 1, pos[1], pos[2] }, i).empty = false;

            if (pos[1] < self.size + 1)
                self.chunkAtDepth(.{ pos[0], pos[1] + 1, pos[2] }, i).empty = false;

            if (pos[2] < self.size + 1)
                self.chunkAtDepth(.{ pos[0], pos[1], pos[2] + 1 }, i).empty = false;
        }

        _ = self.lights.orderedRemove(pos);

        const brightness = getBlockBrigthness(new_block.block_type);

        if (brightness > 0)
            self.lights.putAssumeCapacity(pos, {});
    }
    pub fn updateLighting(self: *Self) void {
        for (self.blocks) |*block|
            @memset(block.illumination[0..], 0);

        const dirs = [6]Vec3i{
            vector.right_3i,
            vector.left_3i,
            vector.forward_3i,
            vector.backward_3i,
            vector.up_3i,
            vector.down_3i,
        };

        for (self.lights.keys()) |cell| {
            self.dfs_stack.clearRetainingCapacity();

            const light = self.blockAt(cell);

            const brightness = getBlockBrigthness(light.block_type);

            for (self.blocks) |*block|
                @memset(block.illumination_calculated[0..], false);

            for (0..6) |i| {
                if (light.illumination[i] < brightness)
                    light.illumination[i] = brightness;
            }

            @memset(light.illumination_calculated[0..], true);

            self.dfs_stack.appendAssumeCapacity(vector.vecToIdx(cell, self.size, self.size));

            while (self.dfs_stack.pop()) |index| {
                const pos: Vec3i = @intCast(vector.idxToVec(index, self.size, self.size));

                for (0..6) |i| {
                    if (self.dfs_stack.items.len >= self.dfs_stack.capacity)
                        return;

                    const dir = dirs[i];

                    const new_pos = pos + dir;

                    if (!self.inBounds(new_pos))
                        continue;

                    const other = self.blockAt(@intCast(new_pos));

                    const dist: u8 = @intCast(vector.dist_3i(@intCast(cell), new_pos));

                    if (dist > brightness)
                        continue;

                    const illumination = brightness - dist;

                    if (other.illumination_calculated[i] or other.illumination[i] >= illumination)
                        continue;

                    other.illumination[i] = illumination;
                    other.illumination_calculated[i] = true;

                    if (other.block_type == .Empty)
                        self.dfs_stack.appendAssumeCapacity(vector.vecToIdx(@intCast(new_pos), self.size, self.size));
                }
            }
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
        const leaf = vector.eq_u(size, vector.one_3u);

        const max_depth: usize = @trunc(@sqrt(@as(f32, @floatFromInt(size[0]))) + 1);

        if (!leaf) {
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
            .leaf = leaf,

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
    Light,

    pub fn textureId(self: Self) ?usize {
        if (self == .Empty)
            return null;

        return @intFromEnum(self);
    }
};
pub const block_brightness = [_]u8{
    0,
    0,
    10,
};
pub fn getBlockBrigthness(block_type: BlockType) u8 {
    return block_brightness[@intFromEnum(block_type)];
}

pub const Block = struct {
    const Self = @This();

    block_type: BlockType,

    illumination: [6]u8 = .{0} ** 6,

    illumination_calculated: [6]bool = .{false} ** 6,

    pub fn init(block_type: BlockType) Self {
        return .{
            .block_type = block_type,
        };
    }
    pub fn getSideIllumination(self: *Self, side: Side) f32 {
        const index = @intFromEnum(side);
        const illumination = @as(f32, @floatFromInt(self.illumination[index])) / @as(f32, @floatFromInt(max_brightness));
        return illumination;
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
