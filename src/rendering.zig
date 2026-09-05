const std = @import("std");
const main = @import("main.zig");
const sdl = @import("sdl");
const utils = @import("utils");
const vector = @import("vector.zig");
const environment = @import("environment.zig");
const raycasting = @import("raycasting.zig");

const App = main.App;
const Allocator = std.mem.Allocator;
const Buffer = utils.Buffer;
const Vec3f = vector.Vec3f;
const Vec3i = vector.Vec3i;
const Side = environment.Side;
const Sprite = environment.Sprite;
const Thread = std.Thread;

const f32_inf = main.f32_inf;

pub fn render(app: *App) !void {
    try renderMap(app);
    try renderSprites(app);
    try display(app);

    try app.window.updateSurface();
}
fn renderMap(app: *App) !void {
    @memset(app.render_threads[0..], false);
    @memset(app.depth_buffer[0..], f32_inf);

    app.render_buffer.fill(.{ 0, 0, 0, 255 });

    const core_count = app.render_threads.len;

    const render_height = app.render_buffer.height;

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

        const thread = try Thread.spawn(.{}, renderMapThread, .{ app, render_y0, render_y1, i });
        thread.detach();
    }

    while (true) {
        var done: u8 = 0;

        for (app.render_threads) |value| {
            if (value) {
                done += 1;
            }
        }

        if (done == core_count) {
            break;
        }
    }
}
fn renderMapThread(app: *App, y0: usize, y1: usize, index: usize) void {
    const width = app.render_buffer.width;
    const height = app.render_buffer.height;

    const plane_width = @as(Vec3f, @splat(@tan(app.camera.fov[0] / 2.0)));
    const plane_height = @as(Vec3f, @splat(@tan(app.camera.fov[1] / 2.0)));

    for (y0..y1) |screen_y| {
        for (0..width) |screen_x| {
            const perc_x = @as(f32, @floatFromInt(screen_x)) / @as(f32, @floatFromInt(width));
            const perc_y = @as(f32, @floatFromInt(screen_y)) / @as(f32, @floatFromInt(height));

            const plane_x = plane_width * @as(Vec3f, @splat(perc_x * 2 - 1));
            const plane_y = plane_height * @as(Vec3f, @splat(perc_y * 2 - 1));

            const target = app.camera.pos + app.camera.right * plane_x + app.camera.up * plane_y + app.camera.forward;

            const dir = vector.normalize(target - app.camera.pos);
            // const dir = target - app.camera.pos;

            const ray = raycasting.RayData.init(app.camera.pos, dir, 64.0);

            // old: 34fps
            // new: 27fps

            if (raycasting.castRayOld(ray, &app.map)) |result| {
                // if (raycasting.castRayNew(ray, &app.map)) |result| {
                const texture = &app.textures.items[result.block.block_type.textureId().?];
                const color = lightColor(sampleBlockTexture(texture, result.tex_coord[0], result.tex_coord[1], result.world_side), result.block.getSideIllumination(result.world_side));

                // const color = [4]u8{ 255, 0, 0, 255 };

                app.render_buffer.setColor(screen_x, screen_y, color);

                const depth_index = utils.idx(screen_x, screen_y, width);
                app.depth_buffer[depth_index] = result.dist;
            }

            if (!app.running)
                return;
        }
    }

    app.render_threads[index] = true;
}
fn display(app: *App) !void {
    @memset(app.render_threads[0..], false);

    const core_count = app.render_threads.len;

    const display_height = app.display_buffer.height;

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

        const thread = try Thread.spawn(.{}, displayThread, .{ app, display_y0, display_y1, i });
        thread.detach();
    }

    while (true) {
        var done: u8 = 0;

        for (app.render_threads) |value| {
            if (value)
                done += 1;
        }

        if (done == core_count)
            break;
    }
}
fn displayThread(app: *App, y0: usize, y1: usize, index: usize) void {
    const width = app.display_buffer.width;
    const height = app.display_buffer.height;

    for (y0..y1) |screen_y| {
        for (0..width) |screen_x| {
            const perc_x = @as(f32, @floatFromInt(screen_x)) / @as(f32, @floatFromInt(width));
            const perc_y = @as(f32, @floatFromInt(screen_y)) / @as(f32, @floatFromInt(height));

            const color = app.render_buffer.sample(perc_x, perc_y).?;
            const corrected_color = [_]u8{ color[2], color[1], color[0], color[3] };

            app.display_buffer.setColor(screen_x, screen_y, corrected_color);

            if (!app.running)
                return;
        }
    }

    app.render_threads[index] = true;
}
fn renderSprites(app: *App) !void {
    std.mem.sort(Sprite, app.sprites.items, app, sortSprite);

    for (app.sprites.items) |sprite| {
        const width = app.render_buffer.width;
        const height = app.render_buffer.height;

        const pos_diff = sprite.pos - app.camera.pos;
        const dot = vector.dot(app.camera.forward, pos_diff);

        if (dot < 0.1)
            continue;

        const texture = &app.textures.items[sprite.texture_id];

        const dist = vector.len(pos_diff);

        const sprite_pos = vector.projectToScreen(&app.camera, sprite.pos, width, height);

        const sprite_x = @as(isize, @intCast(sprite_pos[0]));
        const sprite_y = @as(isize, @intCast(sprite_pos[1]));

        const sprite_width: usize = @trunc(@as(f32, @floatFromInt(sprite.width)) / dist);
        const sprite_height: usize = @trunc(@as(f32, @floatFromInt(sprite.height)) / dist);

        try renderSprite(app, texture, sprite_x, sprite_y, sprite_width, sprite_height, dist);
    }
}
fn renderSprite(app: *App, texture: *Buffer, x: isize, y: isize, width: usize, height: usize, dist: f32) !void {
    @memset(app.render_threads[0..], false);

    const core_count = app.render_threads.len;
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

        const thread = try Thread.spawn(.{}, renderSpriteThread, .{ app, texture, x, y, width, height, y0, y1, dist, i });
        thread.detach();
    }

    while (true) {
        var done: u8 = 0;

        for (app.render_threads) |value| {
            if (value)
                done += 1;
        }

        if (done == core_count)
            break;
    }
}
fn renderSpriteThread(app: *App, texture: *Buffer, x: isize, y: isize, width: usize, height: usize, y0: isize, y1: isize, dist: f32, index: usize) void {
    for (0..width) |sprite_x| {
        var sprite_y = y0;

        while (sprite_y < y1) {
            const perc_x =
                @as(f32, @floatFromInt(sprite_x)) / @as(f32, @floatFromInt(width));
            const perc_y =
                @as(f32, @floatFromInt(sprite_y)) / @as(f32, @floatFromInt(height));

            const color = texture.sample(perc_x, perc_y).?;

            const pos_x = x - @divTrunc(@as(isize, @intCast(width)), 2) + @as(isize, @intCast(sprite_x));
            const pos_y = y - @divTrunc(@as(isize, @intCast(height)), 2) + @as(isize, @intCast(sprite_y));

            if (pos_x >= 0 and pos_x < app.render_buffer.width and pos_y >= 0 and pos_y < app.render_buffer.height) {
                const screen_x: usize = @intCast(pos_x);
                const screen_y: usize = @intCast(pos_y);
                const depth_index = utils.idx(screen_x, screen_y, app.render_buffer.width);
                const depth = app.depth_buffer[depth_index];

                if (dist < depth)
                    app.render_buffer.setColor(screen_x, screen_y, color);
            }

            sprite_y += 1;
        }
    }

    app.render_threads[index] = true;
}
fn sortSprite(app: *App, lh: Sprite, rh: Sprite) bool {
    const dist1 = vector.len(app.camera.pos - lh.pos);
    const dist2 = vector.len(app.camera.pos - rh.pos);

    return dist1 > dist2;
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
pub fn lightColor(color: [4]u8, t: f32) [4]u8 {
    const r: u8 = @trunc(@as(f32, @floatFromInt(color[0])) * t);
    const g: u8 = @trunc(@as(f32, @floatFromInt(color[1])) * t);
    const b: u8 = @trunc(@as(f32, @floatFromInt(color[2])) * t);
    const a = color[3];

    return .{ r, g, b, a };
}
