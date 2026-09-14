const std = @import("std");
const main = @import("main.zig");
const utils = @import("utils");
const sdl = @import("sdl");
const vector = @import("vector.zig");
const raycasting = @import("raycasting.zig");
const noise = @import("noise.zig");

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

pub const ground_threshold: i32 = 0;
pub const update_threshold: i32 = 8;

pub const Map = struct {
    const Self = @This();

    chunk: Chunk,
    blocks: []Block,
    seed: u64,

    max_depth: usize,

    dfs_stack: std.ArrayList(Vec3i),
    lights: std.AutoArrayHashMapUnmanaged(Vec3i, void),
    random: std.Random.DefaultPrng,

    pub fn init(allocator: Allocator, pos: Vec3i, size: usize, seed: u64) !Self {
        const chunk = try Chunk.init(allocator, pos, size);
        const blocks = try allocator.alloc(Block, std.math.pow(usize, size, 3));
        @memset(blocks[0..], .init(.Empty));

        const max_depth: usize = @trunc(@sqrt(@as(f32, @floatFromInt(size))) + 1);

        const dfs_stack = try std.ArrayList(Vec3i).initCapacity(allocator, blocks.len);
        var lights = std.AutoArrayHashMapUnmanaged(Vec3i, void).empty;
        const random = std.Random.DefaultPrng.init(seed);

        try lights.ensureTotalCapacity(allocator, blocks.len);

        return .{
            .chunk = chunk,
            .blocks = blocks,
            .seed = seed,

            .max_depth = max_depth,

            .dfs_stack = dfs_stack,
            .lights = lights,
            .random = random,
        };
    }
    pub fn deinit(self: *Self, allocator: Allocator) void {
        self.chunk.deinit(allocator);

        allocator.free(self.blocks);

        self.dfs_stack.deinit(allocator);
        self.lights.deinit(allocator);
    }
    pub fn updatePos(self: *Self, new_pos: Vec3i) void {
        const rel_pos = new_pos - @as(Vec3i, @splat(@intCast(self.chunk.size / 2)));

        if (vector.eq_i(self.chunk.pos, rel_pos))
            return;

        const delta = @abs(self.chunk.pos - rel_pos);

        if (delta[0] < update_threshold and delta[1] < update_threshold and delta[2] < update_threshold)
            return;

        self.chunk.pos = rel_pos;

        @memset(self.blocks[0..], .init(.Empty));

        for (0..self.chunk.size) |x| {
            for (0..self.chunk.size) |y| {
                for (0..self.chunk.size) |z| {
                    const pos = self.chunk.pos + Vec3i{ @intCast(x), @intCast(y), @intCast(z) };
                    self.generateBlock(pos);
                }
            }
        }

        self.updateLighting();
    }
    pub fn moveBlocks(self: *Self, delta: Vec3i) void {
        for (0..self.chunk.size) |x| {
            for (0..self.chunk.size) |y| {
                for (0..self.chunk.size) |z| {
                    if (delta[0] > 0 and x < self.chunk.size) {
                        const pos1 = self.chunk.pos + Vec3i{ @intCast(self.chunk.size - x), @intCast(y), @intCast(z) };
                        const pos2 = self.chunk.pos + Vec3i{ @intCast(self.chunk.size - x - 1), @intCast(y), @intCast(z) };

                        const block = self.blockAt(pos2);
                        self.set(pos1, block.*);
                        self.generateBlock(pos2);
                    }
                    if (delta[0] < 0 and x > 0) {
                        const pos1 = self.chunk.pos + Vec3i{ @intCast(x), @intCast(y), @intCast(z) };
                        const pos2 = self.chunk.pos + Vec3i{ @intCast(x - 1), @intCast(y), @intCast(z) };

                        const block = self.blockAt(pos1);
                        self.set(pos2, block.*);
                        self.generateBlock(pos1);
                    }

                    if (delta[1] > 0 and y < self.chunk.size) {
                        const pos1 = self.chunk.pos + Vec3i{ @intCast(x), @intCast(self.chunk.size - y), @intCast(z) };
                        const pos2 = self.chunk.pos + Vec3i{ @intCast(x), @intCast(self.chunk.size - y - 1), @intCast(z) };

                        const block = self.blockAt(pos2);
                        self.set(pos1, block.*);
                        self.generateBlock(pos2);
                    }
                    if (delta[1] < 0 and y > 0) {
                        const pos1 = self.chunk.pos + Vec3i{ @intCast(x), @intCast(y), @intCast(z) };
                        const pos2 = self.chunk.pos + Vec3i{ @intCast(x), @intCast(y - 1), @intCast(z) };

                        const block = self.blockAt(pos1);
                        self.set(pos2, block.*);
                        self.generateBlock(pos1);
                    }

                    if (delta[2] > 0 and z < self.chunk.size) {
                        const pos1 = self.chunk.pos + Vec3i{ @intCast(x), @intCast(y), @intCast(self.chunk.size - z) };
                        const pos2 = self.chunk.pos + Vec3i{ @intCast(x), @intCast(y), @intCast(self.chunk.size - z - 1) };

                        const block = self.blockAt(pos2);
                        self.set(pos1, block.*);
                        self.generateBlock(pos2);
                    }
                    if (delta[2] < 0 and z > 0) {
                        const pos1 = self.chunk.pos + Vec3i{ @intCast(x), @intCast(y), @intCast(z) };
                        const pos2 = self.chunk.pos + Vec3i{ @intCast(x), @intCast(y), @intCast(z - 1) };

                        const block = self.blockAt(pos1);
                        self.set(pos2, block.*);
                        self.generateBlock(pos1);
                    }
                }
            }
        }
    }
    pub fn generateBlock(self: *Self, pos: Vec3i) void {
        const result = noise.noise(@as(Vec3f, @floatFromInt(pos)) * @as(Vec3f, @splat(world_gen_scale)));

        if (result > 0.4) {
            const block = Block.init(.Dirt);
            self.set(pos, block);
        }
        if (vector.eq_i(@mod(pos, @as(Vec3i, @splat(8))), vector.zero_3i))
            self.set(pos + vector.up_3i * @as(Vec3i, @splat(2)), .init(.Light));
    }
    pub fn blockAt(self: *Self, pos: Vec3i) *Block {
        const local_pos: Vec3u = @intCast(pos - self.chunk.pos);

        const index = vector.vecToIdx(local_pos, self.chunk.size, self.chunk.size);
        return &self.blocks[index];
    }
    pub fn set(self: *Self, pos: Vec3i, new_block: Block) void {
        if (!self.inBounds(pos))
            return;

        self.blockAt(pos).* = new_block;

        // for (0..self.max_depth) |i| {
        //     self.chunkAtDepth(pos, i).empty = false;

        //     self.chunkAtDepth(.{ pos[0] + 1, pos[1], pos[2] }, i).empty = false;
        //     self.chunkAtDepth(.{ pos[0], pos[1] + 1, pos[2] }, i).empty = false;
        //     self.chunkAtDepth(.{ pos[0], pos[1], pos[2] + 1 }, i).empty = false;
        // }

        _ = self.lights.orderedRemove(pos);

        const brightness = getBlockBrigthness(new_block.block_type);

        if (brightness > 0) {
            std.debug.print("put light {}\n", .{pos});
            self.lights.putAssumeCapacity(pos, {});
        }
    }
    pub fn chunkAt(self: *Self, pos: Vec3u) *Chunk {
        return self.chunk.at(pos);
    }
    pub fn chunkAtDepth(self: *Self, pos: Vec3i, depth: usize) *Chunk {
        var current: usize = 0;

        return self.chunk.atDepth(pos, &current, depth);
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

        std.debug.print("len {}\n", .{self.lights.keys().len});

        for (self.lights.keys()) |cell| {
            std.debug.print("attempt: {}\n", .{cell});

            self.dfs_stack.clearRetainingCapacity();

            if (!self.inBounds(cell))
                continue;

            const light = self.blockAt(cell);

            const brightness = getBlockBrigthness(light.block_type);

            for (self.blocks) |*block|
                @memset(block.illumination_calculated[0..], false);

            for (0..6) |i| {
                if (light.illumination[i] < brightness)
                    light.illumination[i] = brightness;
            }

            @memset(light.illumination_calculated[0..], true);

            self.dfs_stack.appendAssumeCapacity(cell);

            while (self.dfs_stack.pop()) |pos| {
                for (0..6) |i| {
                    if (self.dfs_stack.items.len >= self.dfs_stack.capacity)
                        return;

                    const dir = dirs[i];

                    const new_pos = pos + dir;

                    if (!self.inBounds(new_pos))
                        continue;

                    const other = self.blockAt(new_pos);

                    const dist: u8 = @intCast(vector.dist_3i(cell, new_pos));

                    if (dist > brightness)
                        continue;

                    const illumination = brightness - dist;

                    if (other.illumination_calculated[i] or other.illumination[i] >= illumination)
                        continue;

                    other.illumination[i] = illumination;
                    other.illumination_calculated[i] = true;

                    if (other.block_type == .Empty)
                        self.dfs_stack.appendAssumeCapacity(new_pos);
                }
            }
        }
    }
    pub fn inBounds(self: *Self, pos: Vec3i) bool {
        return self.chunk.inBounds(pos);
    }
};
pub const Chunk = struct {
    const Self = @This();

    pos: Vec3i,
    size: usize,

    children: []Chunk,

    leaf: bool,
    empty: bool = true,

    max_depth: usize,

    pub fn init(allocator: Allocator, pos: Vec3i, size: usize) !Self {
        const children = try allocator.alloc(Self, 8);

        const leaf = size == 1;

        const max_depth: usize = @trunc(@sqrt(@as(f32, @floatFromInt(size))) + 1);

        if (!leaf) {
            for (0..8) |i| {
                const local_pos: Vec3i = @intCast(vector.idxToVec(i, 2, 2));

                const chunk_size = size / 2;
                const chunk_pos = pos + local_pos * @as(Vec3i, @splat(@intCast(chunk_size)));

                const chunk = try Self.init(allocator, chunk_pos, chunk_size);
                children[i] = chunk;
            }
        }

        return .{
            .pos = pos,
            .size = size,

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
    pub fn at(self: *Self, pos: Vec3i) *Self {
        switch (self.leaf) {
            true => return self,
            false => {
                const middle = self.getMiddle();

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
    pub fn atDepth(self: *Self, pos: Vec3i, current: *usize, depth: usize) *Self {
        current.* += 1;

        if (current.* > depth)
            return self;

        switch (self.leaf) {
            true => return self,
            false => {
                const middle = self.getMiddle();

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
        const start = self.pos;
        const end = self.getEnd();

        return pos[0] >= start[0] and pos[0] < end[0] and
            pos[1] >= start[1] and pos[1] < end[1] and
            pos[2] >= start[2] and pos[2] < end[2];
    }
    pub fn getMiddle(self: *Self) Vec3i {
        return (self.pos + self.pos + @as(Vec3i, @splat(@intCast(self.size)))) / vector.two_3i;
    }
    pub fn getEnd(self: *Self) Vec3i {
        return self.pos + @as(Vec3i, @splat(@intCast(self.size)));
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
