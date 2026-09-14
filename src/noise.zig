const std = @import("std");
const vector = @import("vector.zig");

const Vec2f = vector.Vec2f;
const Vec3f = vector.Vec3f;
const Vec2i = vector.Vec2i;
const Vec3i = vector.Vec3i;
const Vec2u = vector.Vec2u;
const Vec3u = vector.Vec3u;

const lerp = vector.lerp;

pub const permutation = [256]u8{ 151, 160, 137, 91, 90, 15, 131, 13, 201, 95, 96, 53, 194, 233, 7, 225, 140, 36, 103, 30, 69, 142, 8, 99, 37, 240, 21, 10, 23, 190, 6, 148, 247, 120, 234, 75, 0, 26, 197, 62, 94, 252, 219, 203, 117, 35, 11, 32, 57, 177, 33, 88, 237, 149, 56, 87, 174, 20, 125, 136, 171, 168, 68, 175, 74, 165, 71, 134, 139, 48, 27, 166, 77, 146, 158, 231, 83, 111, 229, 122, 60, 211, 133, 230, 220, 105, 92, 41, 55, 46, 245, 40, 244, 102, 143, 54, 65, 25, 63, 161, 1, 216, 80, 73, 209, 76, 132, 187, 208, 89, 18, 169, 200, 196, 135, 130, 116, 188, 159, 86, 164, 100, 109, 198, 173, 186, 3, 64, 52, 217, 226, 250, 124, 123, 5, 202, 38, 147, 118, 126, 255, 82, 85, 212, 207, 206, 59, 227, 47, 16, 58, 17, 182, 189, 28, 42, 223, 183, 170, 213, 119, 248, 152, 2, 44, 154, 163, 70, 221, 153, 101, 155, 167, 43, 172, 9, 129, 22, 39, 253, 19, 98, 108, 110, 79, 113, 224, 232, 178, 185, 112, 104, 218, 246, 97, 228, 251, 34, 242, 193, 238, 210, 144, 12, 191, 179, 162, 241, 81, 51, 145, 235, 249, 14, 239, 107, 49, 192, 214, 31, 181, 199, 106, 157, 184, 84, 204, 176, 115, 121, 50, 45, 127, 4, 150, 254, 138, 236, 205, 93, 222, 114, 67, 29, 24, 72, 243, 141, 128, 195, 78, 66, 215, 61, 156, 180 };
pub const p = permutation ** 2;

pub const noise_offset: f32 = 1000;

pub fn noise(pos: Vec3f) f32 {
    var x_f = @abs(pos[0] + noise_offset);
    var y_f = @abs(pos[1] + noise_offset);
    var z_f = @abs(pos[2] + noise_offset);

    const x_i = @as(usize, @floor(x_f)) & 255;
    const y_i = @as(usize, @floor(y_f)) & 255;
    const z_i = @as(usize, @floor(z_f)) & 255;

    x_f -= @floor(x_f);
    y_f -= @floor(y_f);
    z_f -= @floor(z_f);

    const u = fade(x_f);
    const v = fade(y_f);
    const w = fade(z_f);

    const aaa = p[p[p[x_i] + y_i] + z_i];
    const aba = p[p[p[x_i] + y_i + 1] + z_i];
    const aab = p[p[p[x_i] + y_i] + z_i + 1];
    const abb = p[p[p[x_i] + y_i + 1] + z_i + 1];
    const baa = p[p[p[x_i + 1] + y_i] + z_i];
    const bba = p[p[p[x_i + 1] + y_i + 1] + z_i];
    const bab = p[p[p[x_i + 1] + y_i] + z_i + 1];
    const bbb = p[p[p[x_i + 1] + y_i + 1] + z_i + 1];

    var x1: f32 = 0;
    var x2: f32 = 0;

    x1 = lerp(grad(aaa, x_f, y_f, z_f), grad(baa, x_f - 1, y_f, z_f), u);
    x2 = lerp(grad(aba, x_f, y_f - 1, z_f), grad(bba, x_f - 1, y_f - 1, z_f), u);
    const y1 = lerp(x1, x2, v);

    x1 = lerp(grad(aab, x_f, y_f, z_f - 1), grad(bab, x_f - 1, y_f, z_f - 1), u);
    x2 = lerp(grad(abb, x_f, y_f - 1, z_f - 1), grad(bbb, x_f - 1, y_f - 1, z_f - 1), u);
    const y2 = lerp(x1, x2, v);

    // return lerp(y1, y2, w);
    return (lerp(y1, y2, w) + 1) / 2;
}
pub fn fade(t: f32) f32 {
    return ((6 * t - 15) * t + 10) * t * t * t;
}
pub fn grad(hash: i32, x: f32, y: f32, z: f32) f32 {
    const h = hash & 15;

    const u = blk: {
        if (h < 8)
            break :blk x;

        break :blk y;
    };

    const v = blk: {
        if (h < 4)
            break :blk y;

        if (h == 12 or h == 14)
            break :blk x;

        break :blk z;
    };

    const a = blk: {
        if ((h & 1) == 0)
            break :blk u;

        break :blk -u;
    };

    const b = blk: {
        if ((h & 2) == 0)
            break :blk v;

        break :blk -v;
    };

    return a + b;
}
