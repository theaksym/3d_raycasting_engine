const std = @import("std");
const sdl = @import("sdl");
const utils = @import("utils");
const vector = @import("vector.zig");
const environment = @import("environment.zig");
const raycasting = @import("raycasting.zig");
const rendering = @import("rendering.zig");

const Allocator = std.mem.Allocator;
const Key = sdl.Scancode;
const Input = @import("input.zig").Input;
const Buffer = utils.Buffer;
const Window = sdl.video.Window;
const Vec3f = vector.Vec3f;
const Vec2f = vector.Vec2f;
const Vec3i = vector.Vec3i;
const Vec2i = vector.Vec2i;
const Block = environment.Block;
const Map = environment.Map;
const TestMap = environment.TestMap;
const Textures = environment.Textures;
const Sprite = environment.Sprite;
const Sprites = environment.Sprites;
const Light = environment.Light;
const Lights = environment.Lights;

const loadTexture = rendering.loadTexture;

const full_rot = std.math.pi * 2.0;
const half_rot = full_rot / 2.0;
const quart_rot = half_rot / 2.0;

pub const f32_inf = std.math.inf(f32);

pub const App = struct {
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
    test_map: TestMap,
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

        const fps_cap = sdl.extras.FramerateCapper(f32){ .mode = .{ .limited = 180 } };

        const core_count = try std.Thread.getCpuCount();
        const render_threads = try allocator.alloc(bool, core_count);

        const render_buffer = try Buffer.init(allocator, 100, 100);
        render_buffer.fill(.{ 0, 0, 0, 255 });

        const display_buffer = Buffer.from(win_width, win_height, pixels);
        display_buffer.fill(.{ 0, 0, 0, 255 });

        const depth_buffer = try allocator.alloc(f32, render_buffer.width * render_buffer.height);
        @memset(depth_buffer[0..], f32_inf);

        const input = try Input.init(allocator);

        const camera = Camera.init(.{ 0, 2, 0 }, .{ 0, half_rot }, 1, 2.5, .{ full_rot / 4.5, full_rot / 4.5 }, vector.zero_3f);
        const map = Map.empty;
        const test_map = TestMap.init(16, 16, 16, 60);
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
            .test_map = test_map,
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
        self.test_map.deinit(allocator);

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
        self.gameLoop(allocator);
    }
    fn setupMap(self: *App, allocator: Allocator) !void {
        // for (0..10) |x| {
        //     for (0..10) |y| {
        //         try self.map.put(allocator, .{ @as(i32, @intCast(x)) - 5, 0, @as(i32, @intCast(y)) - 5 }, .init(.Dirt));
        //     }
        // }

        _ = self;
        _ = allocator;
    }
    fn setupTextures(self: *App, allocator: Allocator) !void {
        const dirt = try loadTexture("assets/grass_spritesheet.png", allocator);
        const baltazar = try loadTexture("assets/baltazar.png", allocator);
        const untitled = try loadTexture("assets/Untitled.png", allocator);

        try self.textures.append(allocator, dirt);
        try self.textures.append(allocator, baltazar);
        try self.textures.append(allocator, untitled);
    }
    fn setupSprites(self: *App, allocator: Allocator) !void {
        const a = Sprite.init(.{ 5.5, 2, 0.5 }, 100, 100, 1);
        const b = Sprite.init(.{ 5.5, 3.5, 0.5 }, 200, 60, 2);

        try self.sprites.append(allocator, a);
        try self.sprites.append(allocator, b);
    }
    fn gameLoop(self: *App, allocator: Allocator) void {
        while (self.running) {
            self.dt = self.fps_cap.delay();

            std.debug.print("FPS: {}\n", .{1 / self.dt});

            self.handleEvents() catch
                std.debug.print("cant handle events!!!!!!!\n", .{});

            self.streamMap(allocator) catch
                std.debug.print("cant stream map!!!!!\n", .{});

            self.test_map.update(allocator) catch
                std.debug.print("cant update map !!!!!!!!!!\n", .{});

            self.camera.rotate(&self.input, self.dt);
            self.camera.move(&self.input, self.dt);

            rendering.render(self) catch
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
    fn streamMap(self: *App, allocator: Allocator) !void {
        const chunk = try self.test_map.chunkAt(allocator, @as(Vec3i, @trunc(self.camera.pos)));

        const width: i32 = @intCast(self.test_map.chunk_width);
        const height: i32 = @intCast(self.test_map.chunk_height);
        const length: i32 = @intCast(self.test_map.chunk_length);

        const positions = [_]Vec3i{
            chunk.pos + Vec3i{ -1, 0, 0 },
            chunk.pos + Vec3i{ 0, 0, -1 },
            chunk.pos + Vec3i{ -1, 0, -1 },

            chunk.pos + Vec3i{ width, 0, 0 },
            chunk.pos + Vec3i{ 0, 0, length },
            chunk.pos + Vec3i{ width, 0, length },

            chunk.pos + Vec3i{ -1, 0, length },
            chunk.pos + Vec3i{ width, 0, -1 },
        };

        for (positions) |position| {
            _ = try self.test_map.generateChunk(allocator, position);
            _ = try self.test_map.generateChunk(allocator, position + Vec3i{ 0, height, 0 });
            _ = try self.test_map.generateChunk(allocator, position + Vec3i{ 0, -1, 0 });
        }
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
        var x_multiplier = vector.zero_3f;

        if (input.keyDown(.d)) {
            x_multiplier += vector.one_3f;
        }

        if (input.keyDown(.a)) {
            x_multiplier -= vector.one_3f;
        }

        var y_multiplier = vector.zero_3f;

        if (input.keyDown(.e)) {
            y_multiplier += vector.one_3f;
        }

        if (input.keyDown(.q)) {
            y_multiplier -= vector.one_3f;
        }

        var z_multiplier = vector.zero_3f;

        if (input.keyDown(.w)) {
            z_multiplier += vector.one_3f;
        }

        if (input.keyDown(.s)) {
            z_multiplier -= vector.one_3f;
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
