const std = @import("std");
const jv = @import("jv.zig");

pub fn writeCell(writer: *std.Io.Writer, value: []const u8) !void {
    const quote = value.len == 0 or std.mem.indexOfAny(u8, value, ",\"\r\n") != null;
    if (!quote) return writer.writeAll(value);
    try writer.writeByte('"');
    for (value) |byte| {
        if (byte == '"') try writer.writeByte('"');
        try writer.writeByte(byte);
    }
    try writer.writeByte('"');
}

fn writeForcedCell(writer: *std.Io.Writer, value: []const u8) !void {
    try writer.writeByte('"');
    for (value) |byte| {
        if (byte == '"') try writer.writeByte('"');
        try writer.writeByte(byte);
    }
    try writer.writeByte('"');
}

pub fn writeValue(
    writer: *std.Io.Writer,
    alloc: std.mem.Allocator,
    document: jv.Document,
    value: ?*const jv.Node,
) !void {
    const node = value orelse return;
    switch (node.value) {
        .null_value => {},
        .boolean => |boolean| try writer.writeAll(if (boolean) "true" else "false"),
        .number => try writer.writeAll(jv.sourceSlice(document, node)),
        .string => |text| try writeCell(writer, text),
        .object, .array => try writeForcedCell(writer, try jv.stringify(alloc, node)),
    }
}

fn encodedCell(alloc: std.mem.Allocator, value: []const u8) ![]const u8 {
    var output = std.Io.Writer.Allocating.init(alloc);
    try writeCell(&output.writer, value);
    return output.written();
}

test "CSV cells quote only when required and double quotes" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    try std.testing.expectEqualStrings("\"\"", try encodedCell(alloc, ""));
    try std.testing.expectEqualStrings("plain", try encodedCell(alloc, "plain"));
    try std.testing.expectEqualStrings("\"a,b\"", try encodedCell(alloc, "a,b"));
    try std.testing.expectEqualStrings("\"a\"\"b\"", try encodedCell(alloc, "a\"b"));
    try std.testing.expectEqualStrings("\"a\nb\"", try encodedCell(alloc, "a\nb"));
    try std.testing.expectEqualStrings("\"a\rb\"", try encodedCell(alloc, "a\rb"));
}

test "CSV value cells preserve null, missing, strings, numbers, booleans, and nested JSON" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const alloc = arena.allocator();
    const source = "{\"nil\":null,\"empty\":\"\",\"n\":1.50,\"yes\":true,\"nested\": { \"a\" : 1 }}";
    const document = try jv.parse(alloc, source);
    const members = document.root.value.object;
    var output = std.Io.Writer.Allocating.init(alloc);
    try writeValue(&output.writer, alloc, document, null);
    try std.testing.expectEqualStrings("", output.written());
    try writeValue(&output.writer, alloc, document, members[0].value);
    try std.testing.expectEqualStrings("", output.written());
    try writeValue(&output.writer, alloc, document, members[1].value);
    try std.testing.expectEqualStrings("\"\"", output.written());
    try writeValue(&output.writer, alloc, document, members[2].value);
    try std.testing.expectEqualStrings("\"\"1.50", output.written());
    try writeValue(&output.writer, alloc, document, members[3].value);
    try std.testing.expectEqualStrings("\"\"1.50true", output.written());
    try writeValue(&output.writer, alloc, document, members[4].value);
    try std.testing.expectEqualStrings("\"\"1.50true,\"{\"\"a\"\":1}\"", output.written());
}
