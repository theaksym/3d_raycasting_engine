const std = @import("std");
const sdl = @import("sdl");
const utils = @import("utils");

const Allocator = std.mem.Allocator;

const App = struct {
    running: bool = true,

    init_flags: sdl.InitFlags,
    window: sdl.video.Window,

    render_buffer: utils.Buffer,

    pub fn init(allocator: Allocator) !App {
        const init_flags = sdl.InitFlags{ .video = true };

        try sdl.init(init_flags);

        const window = try sdl.video.Window.init("3d_raycasting_engine", 600, 600, .{});

        const size = try window.getSize();
        const width = size[0];
        const height = size[1];

        const render_buffer = try utils.Buffer.init(allocator, width, height);
        render_buffer.fill(.{ 0, 0, 0, 255 });

        return .{
            .init_flags = init_flags,
            .window = window,

            .render_buffer = render_buffer,
        };
    }
    pub fn deinit(self: *App, allocator: Allocator) void {
        self.window.deinit();
        self.render_buffer.deinit(allocator);

        sdl.quit(self.init_flags);
        sdl.shutdown();
    }
    pub fn start(self: *App) !void {
        self.gameLoop();
    }
    fn gameLoop(self: *App) void {
        while (self.running) {
            self.handleEvents() catch
                std.debug.print("cant handle events!!!!!!!", .{});

            self.display() catch
                std.debug.print("cant display!!!", .{});
        }
    }
    fn handleEvents(self: *App) !void {
        while (sdl.events.poll()) |event| {
            switch (event) {
                .quit => self.running = false,
                .terminating => self.running = false,
                else => {},
            }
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
