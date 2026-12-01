///|
/// Tests for Git packfile generation
test "packfile magic and version" {
  let content = Bytes::from_array([b'h', b'e', b'l', b'l', b'o'])
  let packfile = create_blob_packfile(content)

  // Check magic: "PACK"
  assert_eq(packfile[0], b'\x50') // 'P'
  assert_eq(packfile[1], b'\x41') // 'A'
  assert_eq(packfile[2], b'\x43') // 'C'
  assert_eq(packfile[3], b'\x4B') // 'K'

  // Check version: 2
  assert_eq(packfile[4], b'\x00')
  assert_eq(packfile[5], b'\x00')
  assert_eq(packfile[6], b'\x00')
  assert_eq(packfile[7], b'\x02')
}

///|
test "packfile object count" {
  let content = Bytes::from_array([b'h', b'e', b'l', b'l', b'o'])
  let packfile = create_blob_packfile(content)

  // Check object count: 1
  assert_eq(packfile[8], b'\x00')
  assert_eq(packfile[9], b'\x00')
  assert_eq(packfile[10], b'\x00')
  assert_eq(packfile[11], b'\x01')
}

///|
test "packfile blob type encoding" {
  let content = Bytes::from_array([b'h', b'e', b'l', b'l', b'o'])
  let packfile = create_blob_packfile(content)

  // First object byte: type=3 (blob), size=5
  // Format: [MSB=0 | type=011 | size=0101] = 0b00110101 = 0x35
  assert_eq(packfile[12], b'\x35')
}

///|
test "packfile with larger size" {
  // Test size encoding with continuation bytes
  let content : Array[Byte] = []
  for i = 0; i < 100; i = i + 1 {
    content.push(b'x')
  }
  let packfile = create_blob_packfile(
    Bytes::from_array(FixedArray::makei(content.length(), fn(i) { content[i] })),
  )

  // Size=100, type=3
  // First byte: MSB=1 (continue), type=011, size_low=100&0xf=4 → 0b10110100 = 0xb4
  // Second byte: MSB=0, size_rest=100>>4=6 → 0b00000110 = 0x06
  assert_eq(packfile[12], b'\xB4')
  assert_eq(packfile[13], b'\x06')
}

///|
test "packfile trailer is 20 bytes" {
  let content = Bytes::from_array([b'h', b'e', b'l', b'l', b'o'])
  let packfile = create_blob_packfile(content)

  // The packfile should end with a 20-byte SHA-1
  // Total = 12 (header) + object_data + 20 (trailer)
  assert_true(packfile.length() > 32)
}

///|
test "packfile multiple objects" {
  let obj1 = @git.PackObject::new(
    @git.ObjectType::Blob,
    Bytes::from_array([b'a']),
  )
  let obj2 = @git.PackObject::new(
    @git.ObjectType::Blob,
    Bytes::from_array([b'b']),
  )
  let packfile = create_packfile([obj1, obj2])

  // Check object count: 2
  assert_eq(packfile[8], b'\x00')
  assert_eq(packfile[9], b'\x00')
  assert_eq(packfile[10], b'\x00')
  assert_eq(packfile[11], b'\x02')
}

///|
test "create commit packfile" {
  let content = Bytes::from_array([b'h', b'e', b'l', b'l', b'o', b'\n'])
  let commit = @git.Commit::new(
    @git.ObjectId::zero(), // Will be replaced
    [],
    "Test <test@example.com>",
    1700000000L,
    "+0000",
    "Test <test@example.com>",
    1700000000L,
    "+0000",
    "Test commit\n",
  )
  let (commit_id, packfile) = create_commit_packfile(
    content, "hello.txt", commit,
  )

  // Verify commit ID is valid
  assert_true(commit_id.to_hex().length() == 40)

  // Verify packfile has 3 objects
  assert_eq(packfile[8], b'\x00')
  assert_eq(packfile[9], b'\x00')
  assert_eq(packfile[10], b'\x00')
  assert_eq(packfile[11], b'\x03')
}

///|
test "encode type and size small" {
  let result : Array[Byte] = []
  encode_type_and_size(3, 5, result) // blob, size=5
  inspect(result.length(), content="1")
  // 0b00110101 = 0x35
  assert_eq(result[0], b'\x35')
}

///|
test "encode type and size medium" {
  let result : Array[Byte] = []
  encode_type_and_size(3, 100, result) // blob, size=100
  inspect(result.length(), content="2")
  // First: 0b10110100 = 0xb4
  // Second: 0b00000110 = 0x06
  assert_eq(result[0], b'\xB4')
  assert_eq(result[1], b'\x06')
}

///|
test "encode type and size large" {
  let result : Array[Byte] = []
  encode_type_and_size(3, 0x1234, result) // blob, size=4660
  inspect(result.length(), content="3")
  // size=0x1234
  // First: MSB=1, type=3, size&0xf=4 → 0b10110100 = 0xb4
  // size>>4 = 0x123
  // Second: MSB=1, 0x123&0x7f=0x23 → 0b10100011 = 0xa3
  // 0x123>>7 = 0x2
  // Third: MSB=0, 0x2 → 0b00000010 = 0x02
  assert_eq(result[0], b'\xB4')
  assert_eq(result[1], b'\xA3')
  assert_eq(result[2], b'\x02')
}
