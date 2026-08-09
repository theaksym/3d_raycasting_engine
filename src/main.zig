const std = @import("std");
const sdl = @import("sdl");
const utils = @import("utils");
const vector = @import("vector.zig");
const environment = @import("environment.zig");
const raycasting = @import("raycasting.zig");

const Allocator = std.mem.Allocator;
const Keycode = sdl.keycode.Keycode;
const Buffer = utils.Buffer;
const Window = sdl.video.Window;
const Vec3f = vector.Vec3f;
const Vec2f = vector.Vec2f;
const Vec3i = vector.Vec3i;
const Vec2i = vector.Vec2i;
const Block = environment.Block;
const Map = environment.Map;
const Texture = environment.Texture;
const Textures = environment.Textures;
const Sprite = environment.Sprite;
const Sprites = environment.Sprites;

const full_rot = std.math.pi * 2.0;
const half_rot = full_rot / 2.0;
const quart_rot = half_rot / 2.0;

const f32_inf = std.math.inf(f32);

const App = struct {
    running: bool = true,

    init_flags: sdl.InitFlags,
    window: Window,
    fps_cap: sdl.extras.FramerateCapper(f32),
    dt: f32 = 0,
    render_threads: []bool,

    render_buffer: Buffer,
    display_buffer: Buffer,
    depth_buffer: []f32,
    input: Input,

    camera: Camera,
    map: Map,
    textures: Textures,
    sprites: Sprites,

    pub fn init(allocator: Allocator) !App {
        const init_flags = sdl.InitFlags{ .video = true };

        try sdl.init(init_flags);

        const window = try Window.init("3d_raycasting_engine", 600, 600, .{});
        const win_size = try window.getSize();
        const win_width = win_size[0];
        const win_height = win_size[1];

        const surface = try window.getSurface();
        const pixels = surface.getPixels().?;

        try sdl.mouse.setWindowRelativeMode(window, true);

        const fps_cap = sdl.extras.FramerateCapper(f32){ .mode = .{ .limited = 60 } };

        const core_count = try std.Thread.getCpuCount();
        const render_threads = try allocator.alloc(bool, core_count);

        const render_buffer = try Buffer.init(allocator, 100, 100);
        render_buffer.fill(.{ 0, 0, 0, 255 });

        const display_buffer = Buffer.from(win_width, win_height, pixels);
        display_buffer.fill(.{ 0, 0, 0, 255 });

        const depth_buffer = try allocator.alloc(f32, render_buffer.width * render_buffer.height);
        @memset(depth_buffer[0..], f32_inf);

        const input = try Input.init(allocator);

        const camera = Camera.init(vector.zero, .{ 0, half_rot }, 1, 1.5, .{ full_rot / 4.5, full_rot / 4.5 }, vector.zero);
        const map = Map.empty;
        const textures = Textures.empty;
        const sprites = Sprites.empty;

        return .{
            .init_flags = init_flags,
            .window = window,
            .fps_cap = fps_cap,
            .render_threads = render_threads,

            .render_buffer = render_buffer,
            .display_buffer = display_buffer,
            .depth_buffer = depth_buffer,
            .input = input,

            .camera = camera,
            .map = map,
            .textures = textures,
            .sprites = sprites,
        };
    }
    pub fn deinit(self: *App, allocator: Allocator) void {
        sdl.mouse.setWindowRelativeMode(self.window, false) catch
            std.debug.print("cant disable relative mode !!!", .{});

        self.window.deinit();
        self.render_buffer.deinit(allocator);
        allocator.free(self.depth_buffer);
        self.input.deinit(allocator);
        allocator.free(self.render_threads);

        self.map.deinit(allocator);

        for (self.textures.items) |texture| {
            texture.deinit(allocator);
        }

        self.textures.deinit(allocator);
        self.sprites.deinit(allocator);

        sdl.quit(self.init_flags);
        sdl.shutdown();
    }
    pub fn start(self: *App, allocator: Allocator) !void {
        try self.setupMap(allocator);
        try self.setupTextures(allocator);
        try self.setupSprites(allocator);
        self.gameLoop();
    }
    fn setupMap(self: *App, allocator: Allocator) !void {
        try self.map.put(allocator, .{ 5, 0, 0 }, .init(0));
    }
    fn setupTextures(self: *App, allocator: Allocator) !void {
        const dirt = try loadTexture("assets/grass_spritesheet.png", allocator);
        const baltazar = try loadTexture("assets/baltazar.png", allocator);

        try self.textures.append(allocator, dirt);
        try self.textures.append(allocator, baltazar);
    }
    fn setupSprites(self: *App, allocator: Allocator) !void {
        const a = Sprite.init(.{ 7, 2, 1 }, 100, 100, 1, false);

        try self.sprites.append(allocator, a);
    }
    fn gameLoop(self: *App) void {
        while (self.running) {
            self.dt = self.fps_cap.delay();

            std.debug.print("FPS: {}\n", .{1 / self.dt});

            self.handleEvents() catch
                std.debug.print("cant handle events!!!!!!!", .{});

            self.camera.rotate(&self.input, self.dt);
            self.camera.move(&self.input, self.dt);

            self.render() catch
                std.debug.print("cant render!!!!!!!\n", .{});

            if (self.input.keyDown(.escape)) {
                self.running = false;
            }

            self.input.endStep();
        }
    }
    fn handleEvents(self: *App) !void {
        while (sdl.events.poll()) |event| {
            switch (event) {
                .quit => self.running = false,
                .terminating => self.running = false,
                else => {},
            }

            self.input.step(event);
        }
    }
    fn render(self: *App) !void {
        try self.renderMap();
        try self.renderSprites(false);
        try self.display();
        try self.renderSprites(true);

        try self.window.updateSurface();
    }
    fn renderMap(self: *App) !void {
        @memset(self.render_threads[0..], false);
        @memset(self.depth_buffer[0..], f32_inf);

        self.render_buffer.fill(.{ 0, 0, 0, 255 });

        const core_count = self.render_threads.len;

        const render_height = self.render_buffer.height;

        const render_stride = render_height / core_count;

        for (0..core_count) |i| {
            const render_y0 = render_stride * i;
            const render_y1 = blk: {
                if (i < core_count - 1) {
                    break :blk render_stride * (i + 1);
                } else {
                    break :blk render_height;
                }
            };

            const thread = try std.Thread.spawn(.{}, renderMapThread, .{ self, render_y0, render_y1, i });
            thread.detach();
        }

        while (true) {
            var done: u8 = 0;

            for (self.render_threads) |value| {
                if (value) {
                    done += 1;
                }
            }

            if (done == core_count) {
                break;
            }
        }
    }
    fn display(self: *App) !void {
        @memset(self.render_threads[0..], false);

        const core_count = self.render_threads.len;

        const display_height = self.display_buffer.height;

        const display_stride = display_height / core_count;

        for (0..core_count) |i| {
            const display_y0 = display_stride * i;
            const display_y1 = blk: {
                if (i < core_count - 1) {
                    break :blk display_stride * (i + 1);
                } else {
                    break :blk display_height;
                }
            };

            const thread = try std.Thread.spawn(.{}, displayThread, .{ self, display_y0, display_y1, i });
            thread.detach();
        }

        while (true) {
            var done: u8 = 0;

            for (self.render_threads) |value| {
                if (value) {
                    done += 1;
                }
            }

            if (done == core_count) {
                break;
            }
        }
    }
    // tbh i find it kinda amazing that i didnt spit some song lyrics bullshit like i always do
    // maybe because everything has been going well so far so i didnt need to cope
    fn renderSprites(self: *App, displayed: bool) !void {
        std.mem.sort(Sprite, self.sprites.items, self, sortSprite);

        for (self.sprites.items) |sprite| {
            if (sprite.display_directly != displayed) {
                continue;
            }

            const current_buffer = switch (sprite.display_directly) {
                true => &self.display_buffer,
                false => &self.render_buffer,
            };

            const width = current_buffer.width;
            const height = current_buffer.height;

            const pos_diff = sprite.pos - self.camera.pos;
            const dot = vector.dot(self.camera.forward, pos_diff);

            if (dot < 0.1) {
                continue;
            }

            const texture = &self.textures.items[sprite.texture_id];

            const dist = vector.len(pos_diff);

            const sprite_pos = vector.projectToScreen(&self.camera, sprite.pos, width, height);

            const sprite_x = @as(isize, @intCast(sprite_pos[0]));
            const sprite_y = @as(isize, @intCast(sprite_pos[1]));

            const sprite_width: usize = @trunc(@as(f32, @floatFromInt(sprite.width)) / dist);
            const sprite_height: usize = @trunc(@as(f32, @floatFromInt(sprite.height)) / dist);

            try self.renderSprite(texture, sprite_x, sprite_y, sprite_width, sprite_height, dist, sprite.display_directly);
        }
    }
    fn renderSprite(self: *App, texture: *Buffer, x: isize, y: isize, width: usize, height: usize, dist: f32, display_directly: bool) !void {
        @memset(self.render_threads[0..], false);

        const core_count = self.render_threads.len;
        const sprite_stride = height / core_count;

        for (0..core_count) |i| {
            const y0: isize = @intCast(sprite_stride * i);
            const y1: isize = blk: {
                if (i < core_count - 1) {
                    break :blk @intCast(sprite_stride * (i + 1));
                } else {
                    break :blk @intCast(height);
                }
            };

            const thread = try std.Thread.spawn(.{}, renderSpriteThread, .{ self, texture, x, y, width, height, y0, y1, dist, display_directly, i });
            thread.detach();
        }

        while (true) {
            var done: u8 = 0;

            for (self.render_threads) |value| {
                if (value) {
                    done += 1;
                }
            }

            if (done == core_count) {
                break;
            }
        }
    }
    fn renderSpriteThread(ctx: *App, texture: *Buffer, x: isize, y: isize, width: usize, height: usize, y0: isize, y1: isize, dist: f32, display_directly: bool, index: usize) void {
        const current_buffer = switch (display_directly) {
            true => &ctx.display_buffer,
            false => &ctx.render_buffer,
        };

        const width_ratio = @as(f32, @floatFromInt(ctx.render_buffer.width)) / @as(f32, @floatFromInt(current_buffer.width));
        const height_ratio = @as(f32, @floatFromInt(ctx.render_buffer.height)) / @as(f32, @floatFromInt(current_buffer.height));

        for (0..width) |screen_x| {
            var screen_y = y0;

            while (screen_y < y1) {
                const perc_x =
                    @as(f32, @floatFromInt(screen_x)) / @as(f32, @floatFromInt(width));
                const perc_y =
                    @as(f32, @floatFromInt(screen_y)) / @as(f32, @floatFromInt(height));

                const color = texture.sample(perc_x, perc_y).?;
                const corrected_color = switch (display_directly) {
                    true => [_]u8{ color[2], color[1], color[0], color[3] },
                    false => color,
                };

                if (corrected_color[3] != 255) {
                    continue;
                }

                const pos_x = x - @divTrunc(@as(isize, @intCast(width)), 2) + @as(isize, @intCast(screen_x));
                const pos_y = y - @divTrunc(@as(isize, @intCast(height)), 2) + @as(isize, @intCast(screen_y));

                if (pos_x >= 0 and pos_x < current_buffer.width and pos_y >= 0 and pos_y < current_buffer.height) {
                    const depth_x: usize = @trunc(@as(f32, @floatFromInt(pos_x)) * width_ratio);
                    const depth_y: usize = @trunc(@as(f32, @floatFromInt(pos_y)) * height_ratio);
                    const depth_index = utils.idx(depth_x, depth_y, ctx.render_buffer.width);
                    const depth = ctx.depth_buffer[depth_index];

                    if (dist < depth) {
                        current_buffer.setColor(@intCast(pos_x), @intCast(pos_y), corrected_color);
                    }
                }

                screen_y += 1;
            }
        }

        ctx.render_threads[index] = true;
    }
    fn sortSprite(ctx: *App, lh: Sprite, rh: Sprite) bool {
        const dist1 = vector.len(ctx.camera.pos - lh.pos);
        const dist2 = vector.len(ctx.camera.pos - rh.pos);

        return dist1 > dist2;
    }
    fn renderMapThread(ctx: *App, y0: usize, y1: usize, index: usize) void {
        const width = ctx.render_buffer.width;
        const height = ctx.render_buffer.height;

        const plane_width = @as(Vec3f, @splat(@tan(ctx.camera.fov[0] / 2.0)));
        const plane_height = @as(Vec3f, @splat(@tan(ctx.camera.fov[1] / 2.0)));

        for (y0..y1) |screen_y| {
            for (0..width) |screen_x| {
                const perc_x = @as(f32, @floatFromInt(screen_x)) / @as(f32, @floatFromInt(width));
                const perc_y = @as(f32, @floatFromInt(screen_y)) / @as(f32, @floatFromInt(height));

                const plane_x = plane_width * @as(Vec3f, @splat(perc_x * 2 - 1));
                const plane_y = plane_height * @as(Vec3f, @splat(perc_y * 2 - 1));

                const target = ctx.camera.pos + ctx.camera.right * plane_x + ctx.camera.up * plane_y + ctx.camera.forward;
                const dir = vector.normalize(target - ctx.camera.pos);

                const ray = raycasting.RayData.init(ctx.camera.pos, dir, 10.0);

                if (raycasting.cast_ray(ray, &ctx.map)) |result| {
                    const texture = &ctx.textures.items[result.block.texture_id];
                    const color = sampleBlockTexture(texture, result.tex_coord[0], result.tex_coord[1], result.side);
                    ctx.render_buffer.setColor(screen_x, screen_y, color);

                    const depth_index = utils.idx(screen_x, screen_y, ctx.render_buffer.width);
                    ctx.depth_buffer[depth_index] = result.dist;
                }

                if (!ctx.running) {
                    return;
                }
            }
        }

        ctx.render_threads[index] = true;
    }
    fn displayThread(ctx: *App, y0: usize, y1: usize, index: usize) void {
        const width = ctx.display_buffer.width;
        const height = ctx.display_buffer.height;

        for (y0..y1) |screen_y| {
            for (0..width) |screen_x| {
                const perc_x = @as(f32, @floatFromInt(screen_x)) / @as(f32, @floatFromInt(width));
                const perc_y = @as(f32, @floatFromInt(screen_y)) / @as(f32, @floatFromInt(height));

                const color = ctx.render_buffer.sample(perc_x, perc_y).?;
                const corrected_color = [_]u8{ color[2], color[1], color[0], color[3] };

                ctx.display_buffer.setColor(screen_x, screen_y, corrected_color);

                if (!ctx.running) {
                    return;
                }
            }
        }

        ctx.render_threads[index] = true;
    }
};
const Input = struct {
    old_keyboard_keys: []bool,
    new_keyboard_keys: []bool,

    old_mouse_pos: [2]f32 = .{ 0, 0 },
    new_mouse_pos: [2]f32 = .{ 0, 0 },
    mouse_delta: [2]f32 = .{ 0, 0 },

    pub fn init(allocator: Allocator) !Input {
        const len = @typeInfo(Keycode).@"enum".fields.len;

        const old_keyboard_keys = try allocator.alloc(bool, len);
        const new_keyboard_keys = try allocator.alloc(bool, len);

        @memset(new_keyboard_keys[0..], false);
        @memset(old_keyboard_keys[0..], false);

        return .{
            .old_keyboard_keys = old_keyboard_keys,
            .new_keyboard_keys = new_keyboard_keys,
        };
    }
    pub fn deinit(self: *Input, allocator: Allocator) void {
        allocator.free(self.old_keyboard_keys);
        allocator.free(self.new_keyboard_keys);
    }
    pub fn step(self: *Input, event: sdl.events.Event) void {
        switch (event) {
            .key_down => |key| {
                const index = @intFromEnum(key.key.?);
                self.new_keyboard_keys[index] = true;
            },
            .key_up => |key| {
                const index = @intFromEnum(key.key.?);
                self.new_keyboard_keys[index] = false;
            },
            .mouse_motion => |motion| {
                self.new_mouse_pos[0] = motion.x;
                self.new_mouse_pos[1] = motion.y;

                self.mouse_delta[0] = motion.x_rel;
                self.mouse_delta[1] = motion.y_rel;
            },
            else => {},
        }
    }
    pub fn endStep(self: *Input) void {
        @memcpy(self.old_keyboard_keys[0..], self.new_keyboard_keys[0..]);
        self.old_mouse_pos = self.new_mouse_pos;
        @memset(self.mouse_delta[0..], 0);
    }
    pub fn keyDown(self: *Input, key: Keycode) bool {
        const index = @intFromEnum(key);
        return self.new_keyboard_keys[index];
    }
    pub fn keyUp(self: *Input, key: Keycode) bool {
        const index = @intFromEnum(key);
        return !self.new_keyboard_keys[index];
    }
    pub fn keyPressed(self: *Input, key: Keycode) bool {
        const index = @intFromEnum(key);
        return self.new_keyboard_keys[index] and !self.old_keyboard_keys[index];
    }
    pub fn keyReleased(self: *Input, key: Keycode) bool {
        const index = @intFromEnum(key);
        return !self.new_keyboard_keys[index] and self.old_keyboard_keys[index];
    }
};
pub const Camera = struct {
    pos: Vec3f,
    rot: Vec2f,

    rot_speed: f32,
    move_speed: f32,
    fov: Vec2f,
    offset: Vec3f,

    right: Vec3f = .{ 0, 0, 0 },
    up: Vec3f = .{ 0, 0, 0 },
    forward: Vec3f = .{ 0, 0, 0 },

    pub fn init(pos: Vec3f, rot: Vec2f, rot_speed: f32, move_speed: f32, fov: Vec2f, offset: Vec3f) Camera {
        return .{
            .pos = pos,
            .rot = rot,
            .rot_speed = rot_speed,
            .move_speed = move_speed,
            .fov = fov,
            .offset = offset,
        };
    }
    pub fn rotate(self: *Camera, input: *Input, dt: f32) void {
        const delta_x = input.mouse_delta[0] * self.rot_speed * dt;
        const delta_y = input.mouse_delta[1] * self.rot_speed * dt;

        self.rot[0] = remRot(self.rot[0] + delta_x);
        self.rot[1] = std.math.clamp(self.rot[1] + delta_y, quart_rot + 0.01, full_rot - quart_rot + 0.01);

        const dir = vector.normalize(vector.rotToDir(self.rot));

        self.right = vector.normalize(vector.cross(dir, .{ 0, 1, 0 }));
        self.up = vector.normalize(vector.cross(dir, self.right));
        self.forward = dir;
    }
    pub fn move(self: *Camera, input: *Input, dt: f32) void {
        var x_multiplier = vector.zero;

        if (input.keyDown(.d)) {
            x_multiplier += vector.one;
        }

        if (input.keyDown(.a)) {
            x_multiplier -= vector.one;
        }

        var y_multiplier = vector.zero;

        if (input.keyDown(.e)) {
            y_multiplier += vector.one;
        }

        if (input.keyDown(.q)) {
            y_multiplier -= vector.one;
        }

        var z_multiplier = vector.zero;

        if (input.keyDown(.w)) {
            z_multiplier += vector.one;
        }

        if (input.keyDown(.s)) {
            z_multiplier -= vector.one;
        }

        const right = vector.normalize(Vec3f{ self.right[0], 0, self.right[2] });
        const up = Vec3f{ 0, 1, 0 };
        const forward = vector.normalize(Vec3f{ self.forward[0], 0, self.forward[2] });

        self.pos += (right * x_multiplier + up * y_multiplier + forward * z_multiplier) * @as(Vec3f, @splat(dt * self.move_speed));
    }
};

pub fn remRot(rot: f32) f32 {
    if (rot < 0) {
        return full_rot - rot;
    }

    if (rot > full_rot) {
        return rot - full_rot;
    }

    return rot;
}
pub fn loadTexture(path: [:0]const u8, allocator: Allocator) !Buffer {
    const file = blk: {
        const temp = try sdl.image.loadFile(path);
        defer temp.deinit();
        break :blk try temp.convertFormat(.packed_abgr_8_8_8_8);
    };

    const width = file.getWidth();
    const height = file.getHeight();

    const pixels = file.getPixels().?;
    const buffer = try Buffer.init(allocator, width, height);

    @memcpy(buffer.colors[0..], pixels[0..]);

    file.deinit();

    return buffer;
}
pub fn sampleBlockTexture(buffer: *Buffer, perc_x: f32, perc_y: f32, side: environment.Side) [4]u8 {
    const index: usize = @intFromEnum(side);

    const one_width = buffer.width / 6;
    const offset = (one_width) * index;
    const pos_x = std.math.clamp(@as(usize, @trunc(@as(f32, @floatFromInt(one_width)) * perc_x)) + offset, 0, buffer.width - 1);
    const pos_y = std.math.clamp(@as(usize, @trunc(@as(f32, @floatFromInt(buffer.height)) * perc_y)), 0, buffer.height - 1);
    return buffer.getColor(pos_x, pos_y).?;
}
pub fn main() !void {
    var allocator = std.heap.DebugAllocator(.{}).init;
    const gpa = allocator.allocator();

    var app = try App.init(gpa);
    defer {
        app.deinit(gpa);
        _ = allocator.deinit();
    }

    try app.start(gpa);
}
