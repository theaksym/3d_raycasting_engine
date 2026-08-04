pub const Block = struct {
    texture_id: usize,

    pub fn init(texture_id: usize) Block {
        return .{ .texture_id = texture_id };
    }
};
