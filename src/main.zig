const std = @import("std");
const sdl = @import("sdl");
const utils = @import("utils");
const vector = @import("vector.zig");
const environment = @import("environment.zig");
const raycasting = @import("raycasting.zig");

const Allocator = std.mem.Allocator;
const Keycode = sdl.keycode.Keycode;
const Vec3f = vector.Vec3f;
const Vec2f = vector.Vec2f;
const Vec3i = vector.Vec3i;
const Vec2i = vector.Vec2i;
const Block = environment.Block;

const full_rot = std.math.pi * 2.0;
const half_rot = full_rot / 2.0;
const quart_rot = half_rot / 2.0;

const App = struct {
    running: bool = true,

    init_flags: sdl.InitFlags,
    window: sdl.video.Window,
    fps_cap: sdl.extras.FramerateCapper(f32),
    dt: f32 = 0,

    render_buffer: utils.Buffer,
    input: Input,

    camera: Camera,
    map: std.AutoHashMap(Vec3i, Block),

    pub fn init(allocator: Allocator) !App {
        const init_flags = sdl.InitFlags{ .video = true };

        try sdl.init(init_flags);

        const window = try sdl.video.Window.init("3d_raycasting_engine", 600, 600, .{});

        try sdl.mouse.setWindowRelativeMode(window, true);

        const fps_cap = sdl.extras.FramerateCapper(f32){ .mode = .{ .limited = 60 } };

        const render_buffer = try utils.Buffer.init(allocator, 25, 25);
        render_buffer.fill(.{ 0, 0, 0, 255 });

        const input = try Input.init(allocator);

        const camera = Camera.init(vector.zero, .{ 0, -half_rot }, 0.5, 0.5, .{ full_rot / 4.5, full_rot / 4.5 }, vector.zero);
        const map = std.AutoHashMap(Vec3i, Block).init(allocator);

        return .{
            .init_flags = init_flags,
            .window = window,
            .fps_cap = fps_cap,

            .render_buffer = render_buffer,
            .input = input,

            .camera = camera,
            .map = map,
        };
    }
    pub fn deinit(self: *App, allocator: Allocator) void {
        sdl.mouse.setWindowRelativeMode(self.window, false) catch
            std.debug.print("cant disable relative mode !!!", .{});

        self.window.deinit();
        self.render_buffer.deinit(allocator);
        self.input.deinit(allocator);

        self.map.deinit();

        sdl.quit(self.init_flags);
        sdl.shutdown();
    }
    pub fn start(self: *App) !void {
        const count = try std.Thread.getCpuCount();
        std.debug.print("{}\n", .{count});

        try self.setupMap();
        self.gameLoop();
    }
    fn setupMap(self: *App) !void {
        try self.map.put(.{ 5, 0, 0 }, .init(0));
        try self.map.put(.{ 0, 0, 5 }, .init(0));
    }
    fn gameLoop(self: *App) void {
        while (self.running) {
            self.dt = self.fps_cap.delay();

            self.handleEvents() catch
                std.debug.print("cant handle events!!!!!!!", .{});

            self.display() catch
                std.debug.print("cant display!!!", .{});

            self.camera.rotate(&self.input, self.dt);
            self.camera.move(&self.input, self.dt);

            self.render() catch
                std.debug.print("cant render!!!!!!!", .{});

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
    fn display(self: *App) !void {
        const surface = try self.window.getSurface();
        const pixels = surface.getPixels().?;

        const width = surface.getWidth();
        const height = surface.getHeight();

        for (0..height) |screen_y| {
            for (0..width) |screen_x| {
                const perc_x = @as(f32, @floatFromInt(screen_x)) / @as(f32, @floatFromInt(width));
                const perc_y = @as(f32, @floatFromInt(screen_y)) / @as(f32, @floatFromInt(height));

                const sampled_color = self.render_buffer.sample(perc_x, perc_y).?;

                const index = utils.idx(screen_x, screen_y, width) * 4;

                pixels[index] = sampled_color[2];
                pixels[index + 1] = sampled_color[1];
                pixels[index + 2] = sampled_color[0];
                pixels[index + 3] = sampled_color[3];
            }
        }

        try self.window.updateSurface();
    }
    fn render(self: *App) !void {
        self.render_buffer.fill(.{ 0, 0, 0, 255 });

        try self.renderMap();
    }
    fn renderMap(self: *App) !void {
        const width = self.render_buffer.width;
        const height = self.render_buffer.height;

        const plane_width = @as(Vec3f, @splat(@tan(self.camera.fov[0] / 2.0)));
        const plane_height = @as(Vec3f, @splat(@tan(self.camera.fov[1] / 2.0)));

        for (0..width) |screen_x| {
            for (0..height) |screen_y| {
                const perc_x = @as(f32, @floatFromInt(screen_x)) / @as(f32, @floatFromInt(width)) * 2 - 1;
                const perc_y = @as(f32, @floatFromInt(screen_y)) / @as(f32, @floatFromInt(height)) * 2 - 1;

                const plane_x = plane_width * @as(Vec3f, @splat(perc_x));
                const plane_y = plane_height * @as(Vec3f, @splat(perc_y));

                const target = self.camera.pos + self.camera.right * plane_x + self.camera.up * plane_y + self.camera.forward;
                const dir = vector.normalize(target - self.camera.pos);

                const ray = raycasting.RayData.init(self.camera.pos, dir, 25.0);

                if (raycasting.cast_ray(ray, &self.map)) |_| {
                    self.render_buffer.setColor(screen_x, screen_y, .{ 255, 0, 0, 255 });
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
        self.rot[1] = std.math.clamp(self.rot[1] + delta_y, quart_rot, full_rot - quart_rot);

        const dir = vector.rotToDir(self.rot);

        self.right = vector.cross(dir, .{ 0, 1, 0 });
        self.up = vector.cross(dir, self.right);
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

    try app.start();
}
