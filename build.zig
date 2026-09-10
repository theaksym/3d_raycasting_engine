const std = @import("std");

pub fn build(b: *std.Build) void {
    const optimize = b.standardOptimizeOption(.{ .preferred_optimize_mode = .ReleaseFast });
    const linux_target = b.resolveTargetQuery(.{ .os_tag = .linux });
    const windows_target = b.resolveTargetQuery(.{ .os_tag = .windows });

    const main_exe = b.addExecutable(.{ .name = "3d_raycasting_engine", .root_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .optimize = optimize,
        .target = linux_target,
    }) });

    b.installArtifact(main_exe);

    const sdl_dep = b.dependency("sdl3", .{ .optimize = optimize, .target = linux_target, .ext_image = true });
    main_exe.root_module.addImport("sdl", sdl_dep.module("sdl3"));

    const utils_dep = b.dependency("pixel_utils", .{ .optimize = optimize, .target = linux_target });
    main_exe.root_module.addImport("utils", utils_dep.module("pixel_utils"));

    const tests = b.addTest(.{ .name = "tests", .root_module = b.createModule(.{
        .root_source_file = b.path("src/tests.zig"),
        .optimize = optimize,
        .target = linux_target,
    }) });

    const run_arti = b.addRunArtifact(main_exe);
    const run_step = b.step("run", "Run the executable");
    run_step.dependOn(&run_arti.step);

    const test_arti = b.addRunArtifact(tests);
    const test_step = b.step("test", "Run the tests");
    test_step.dependOn(&test_arti.step);

    const win_exe = b.addExecutable(.{ .name = "3d_raycasting_engine", .root_module = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .optimize = optimize,
        .target = windows_target,
    }) });

    b.installArtifact(win_exe);

    const win_sdl_dep = b.dependency("sdl3", .{ .optimize = optimize, .target = windows_target, .ext_image = true });
    win_exe.root_module.addImport("sdl", win_sdl_dep.module("sdl3"));

    const win_utils_dep = b.dependency("pixel_utils", .{ .optimize = optimize, .target = windows_target });
    win_exe.root_module.addImport("utils", win_utils_dep.module("pixel_utils"));
}
