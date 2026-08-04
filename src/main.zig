const std = @import("std");
const sdl = @import("sdl");
const utils = @import("utils");
const vector = @import("vector.zig");
const environment = @import("environment.zig");
const raycasting = @import("raycasting.zig");

const Allocator = std.mem.Allocator;
const Keycode = sdl.keycode.Keycode;
const Vec3f = vector.Vec3f;
const Vec3i = vector.Vec3i;
const Block = environment.Block;

const App = struct {
    running: bool = true,

    init_flags: sdl.InitFlags,
    window: sdl.video.Window,
    fps_cap: sdl.extras.FramerateCapper(f32),
    dt: f32 = 0,

    render_buffer: utils.Buffer,
    input: Input,

    map: std.AutoHashMap(Vec3i, Block),

    pub fn init(allocator: Allocator) !App {
        const init_flags = sdl.InitFlags{ .video = true };

        try sdl.init(init_flags);

        const window = try sdl.video.Window.init("3d_raycasting_engine", 600, 600, .{});

        try sdl.mouse.setWindowRelativeMode(window, true);

        const fps_cap = sdl.extras.FramerateCapper(f32){ .mode = .{ .limited = 60 } };

        const size = try window.getSize();
        const width = size[0];
        const height = size[1];

        const render_buffer = try utils.Buffer.init(allocator, width, height);
        render_buffer.fill(.{ 0, 0, 0, 255 });

        const input = try Input.init(allocator);

        const map = std.AutoHashMap(Vec3i, Block).init(allocator);

        return .{
            .init_flags = init_flags,
            .window = window,
            .fps_cap = fps_cap,

            .render_buffer = render_buffer,
            .input = input,

            .map = map,
        };
    }
    pub fn deinit(self: *App, allocator: Allocator) void {
        sdl.mouse.setWindowRelativeMode(self.window, false) catch std.debug.print("cant disable relative mode !!!", .{});

        self.window.deinit();
        self.render_buffer.deinit(allocator);
        self.input.deinit(allocator);

        self.map.deinit();

        sdl.quit(self.init_flags);
        sdl.shutdown();
    }
    pub fn start(self: *App) !void {
        self.gameLoop();
    }
    fn gameLoop(self: *App) void {
        while (self.running) {
            self.dt = self.fps_cap.delay();

            self.handleEvents() catch
                std.debug.print("cant handle events!!!!!!!", .{});

            self.display() catch
                std.debug.print("cant display!!!", .{});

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

        for (0..self.render_buffer.colors.len / 4) |i| {
            const index = i * 4;
            pixels[index] = self.render_buffer.colors[index + 2];
            pixels[index + 1] = self.render_buffer.colors[index + 1];
            pixels[index + 2] = self.render_buffer.colors[index];
            pixels[index + 3] = self.render_buffer.colors[index + 3];
        }

        try self.window.updateSurface();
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
