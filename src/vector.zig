pub const Vec3f = @Vector(3, f32);
pub const Vec3i = @Vector(3, i32);
pub const Vec2f = @Vector(2, f32);

pub fn len_3f(vec: Vec3f) f32 {
    const temp = vec * vec;
    return @sqrt(temp[0] + temp[1] + temp[2]);
}
pub fn normalize_3f(vec: Vec3f) Vec3f {
    const len = len_3f(vec);
    return vec / @as(Vec3f, @splat(len));
}

// tbh still thinking because a simd vec is quite large...
// i could use [3]f32 when i dont need math operations
// but i dont know how to name it
// so ig i'll just stick to simd because i like doing a + b
// then i can do something with the array
