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

const full_rot = std.math.pi * 2.0;
const half_rot = full_rot / 2.0;
const quart_rot = half_rot / 2.0;

const App = struct {
    running: bool = true,

    init_flags: sdl.InitFlags,
    window: Window,
    fps_cap: sdl.extras.FramerateCapper(f32),
    dt: f32 = 0,
    render_threads: []bool,

    render_buffer: Buffer,
    display_buffer: Buffer,
    input: Input,

    camera: Camera,
    map: Map,
    textures: Textures,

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

        const input = try Input.init(allocator);

        const camera = Camera.init(vector.zero, .{ 0, half_rot }, 1, 1.5, .{ full_rot / 4.5, full_rot / 4.5 }, vector.zero);
        const map = Map.empty;
        const textures = Textures.empty;

        return .{
            .init_flags = init_flags,
            .window = window,
            .fps_cap = fps_cap,
            .render_threads = render_threads,

            .render_buffer = render_buffer,
            .display_buffer = display_buffer,
            .input = input,

            .camera = camera,
            .map = map,
            .textures = textures,
        };
    }
    pub fn deinit(self: *App, allocator: Allocator) void {
        sdl.mouse.setWindowRelativeMode(self.window, false) catch
            std.debug.print("cant disable relative mode !!!", .{});

        self.window.deinit();
        self.render_buffer.deinit(allocator);
        self.input.deinit(allocator);
        allocator.free(self.render_threads);

        self.map.deinit(allocator);

        for (self.textures.items) |texture| {
            texture.deinit(allocator);
        }

        self.textures.deinit(allocator);

        sdl.quit(self.init_flags);
        sdl.shutdown();
    }
    pub fn start(self: *App, allocator: Allocator) !void {
        try self.setupMap(allocator);
        try self.setupTextures(allocator);
        self.gameLoop();
    }
    fn setupMap(self: *App, allocator: Allocator) !void {
        try self.map.put(allocator, .{ 5, 0, 0 }, .init(0));
        try self.map.put(allocator, .{ 4, 0, 0 }, .init(0));
        try self.map.put(allocator, .{ 4, 0, 1 }, .init(0));
        try self.map.put(allocator, .{ 0, 0, 5 }, .init(0));
        try self.map.put(allocator, .{ 1, 1, 5 }, .init(0));
    }
    fn setupTextures(self: *App, allocator: Allocator) !void {
        const dirt = try Texture.init("assets/grass_spritesheet.png", allocator);

        try self.textures.append(allocator, dirt);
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
        @memset(self.render_threads[0..], false);

        self.render_buffer.fill(.{ 0, 0, 0, 255 });

        const core_count = self.render_threads.len;

        const render_height = self.render_buffer.height;
        const display_height = self.display_buffer.height;

        const render_stride = render_height / core_count;
        const display_stride = display_height / core_count;

        for (0..core_count) |i| {
            const render_y0 = render_stride * i;
            const render_y1 = render_stride * (i + 1);
            const display_y0 = display_stride * i;
            const display_y1 = display_stride * (i + 1);

            const thread = try std.Thread.spawn(.{}, renderThreadRoutine, .{ self, render_y0, render_y1, display_y0, display_y1, i });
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

        try self.window.updateSurface();
    }
    fn renderThreadRoutine(ctx: *App, render_y0: usize, render_y1: usize, display_y0: usize, display_y1: usize, index: usize) void {
        ctx.renderThread(render_y0, render_y1);
        ctx.displayThread(display_y0, display_y1);

        ctx.render_threads[index] = true;
    }
    fn renderThread(ctx: *App, y0: usize, y1: usize) void {
        const width = ctx.render_buffer.width;
        const height = ctx.render_buffer.height;

        const plane_width = @as(Vec3f, @splat(@tan(ctx.camera.fov[0] / 2.0)));
        const plane_height = @as(Vec3f, @splat(@tan(ctx.camera.fov[1] / 2.0)));

        for (y0..y1) |screen_y| {
            for (0..width) |screen_x| {
                const perc_x = @as(f32, @floatFromInt(screen_x)) / @as(f32, @floatFromInt(width)) * 2 - 1;
                const perc_y = @as(f32, @floatFromInt(screen_y)) / @as(f32, @floatFromInt(height)) * 2 - 1;

                const plane_x = plane_width * @as(Vec3f, @splat(perc_x));
                const plane_y = plane_height * @as(Vec3f, @splat(perc_y));

                const target = ctx.camera.pos + ctx.camera.right * plane_x + ctx.camera.up * plane_y + ctx.camera.forward;
                const dir = vector.normalize(target - ctx.camera.pos);

                const ray = raycasting.RayData.init(ctx.camera.pos, dir, 10.0);

                if (raycasting.cast_ray(ray, &ctx.map)) |result| {
                    const texture = &ctx.textures.items[result.block.texture_id];
                    const color = texture.sample(result.tex_coord[0], result.tex_coord[1], result.side);
                    ctx.render_buffer.setColor(screen_x, screen_y, color);
                }

                if (!ctx.running) {
                    return;
                }
            }
        }
    }
    fn displayThread(ctx: *App, y0: usize, y1: usize) void {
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
const Camera = struct {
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
