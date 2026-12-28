class_name AviWriter
extends RefCounted
## Minimal Motion-JPEG AVI writer for highlight clips.
##
## Writes a plain RIFF AVI file with one video stream (MJPG frames), the
## standard hdrl (avih + strl with strh/strf BITMAPINFOHEADER) header, a movi
## list of 00dc chunks and an idx1 keyframe index. The written files were read
## and decoded with ffprobe / ffmpeg; they were not tried in every video
## player application.
## No external tools or ffmpeg are needed: Godot encodes each frame as JPEG and
## this class wraps the frames into the container.
##
## RIFF sizes: every LIST size counts the bytes after its size field (the list
## type fourcc plus its sub-chunks). The idx1 offsets are relative to the start
## of the "movi" fourcc (the first frame chunk starts at 4).

var _file: FileAccess
var _width := 0
var _height := 0
var _fps := 30
var _frames := 0
var _index: Array = []      # [{offset, size}]
var _movi_list_pos := 0     # position of the movi LIST size field
var _movi_fourcc_pos := 0   # position of the "movi" fourcc
var _avih_max_bytes_pos := 0
var _avih_frames_pos := 0
var _strh_length_pos := 0
var _strh_bufsize_pos := 0
var _max_frame := 0
var _open := false
var error := ""


func is_open() -> bool:
	return _open


func frame_count() -> int:
	return _frames


func open(path: String, width: int, height: int, fps: int) -> bool:
	if _open:
		close()
	error = ""
	if width <= 0 or height <= 0 or width > 4096 or height > 4096:
		error = "Invalid video size."
		return false
	if fps <= 0 or fps > 240:
		error = "Invalid frame rate."
		return false
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		error = "Could not create the clip file."
		return false
	_width = width
	_height = height
	_fps = fps
	_frames = 0
	_index.clear()
	_max_frame = 0
	_write_headers()
	_open = true
	return true


func _write_headers() -> void:
	_file.store_buffer("RIFF".to_ascii_buffer())
	_file.store_32(0) # RIFF size, patched in close()
	_file.store_buffer("AVI ".to_ascii_buffer())

	# LIST hdrl
	_file.store_buffer("LIST".to_ascii_buffer())
	var hdrl_size_pos := _file.get_position()
	_file.store_32(0)
	_file.store_buffer("hdrl".to_ascii_buffer())

	# avih (MainAVIHeader, 56 bytes)
	_file.store_buffer("avih".to_ascii_buffer())
	_file.store_32(56)
	_file.store_32(int(round(1_000_000.0 / float(_fps)))) # dwMicroSecPerFrame
	_avih_max_bytes_pos = _file.get_position()
	_file.store_32(0) # dwMaxBytesPerSec (patched in close)
	_file.store_32(0) # dwPaddingGranularity
	_file.store_32(0x10) # dwFlags: AVIF_HASINDEX
	_avih_frames_pos = _file.get_position()
	_file.store_32(0) # dwTotalFrames (patched in close)
	_file.store_32(0) # dwInitialFrames
	_file.store_32(1) # dwStreams
	_file.store_32(0) # dwSuggestedBufferSize (patched in close)
	_file.store_32(_width)
	_file.store_32(_height)
	for i in 4:
		_file.store_32(0) # dwReserved[4]

	# LIST strl
	_file.store_buffer("LIST".to_ascii_buffer())
	var strl_size_pos := _file.get_position()
	_file.store_32(0)
	_file.store_buffer("strl".to_ascii_buffer())

	# strh (AVIStreamHeader, 56 bytes)
	_file.store_buffer("strh".to_ascii_buffer())
	_file.store_32(56)
	_file.store_buffer("vids".to_ascii_buffer()) # fccType
	_file.store_buffer("MJPG".to_ascii_buffer()) # fccHandler
	_file.store_32(0) # dwFlags
	_file.store_16(0) # wPriority
	_file.store_16(0) # wLanguage
	_file.store_32(0) # dwInitialFrames
	_file.store_32(1) # dwScale
	_file.store_32(_fps) # dwRate
	_file.store_32(0) # dwStart
	_strh_length_pos = _file.get_position()
	_file.store_32(0) # dwLength (patched in close)
	_strh_bufsize_pos = _file.get_position()
	_file.store_32(0) # dwSuggestedBufferSize (patched in close)
	_file.store_32(10000) # dwQuality
	_file.store_32(0) # dwSampleSize
	_file.store_16(0) # rcFrame.left
	_file.store_16(0) # rcFrame.top
	_file.store_16(_width) # rcFrame.right
	_file.store_16(_height) # rcFrame.bottom

	# strf (BITMAPINFOHEADER, 40 bytes including the leading biSize field)
	_file.store_buffer("strf".to_ascii_buffer())
	_file.store_32(40)
	_file.store_32(40) # biSize (sizeof BITMAPINFOHEADER)
	_file.store_32(_width) # biWidth
	_file.store_32(_height) # biHeight
	_file.store_16(1) # biPlanes
	_file.store_16(24) # biBitCount
	_file.store_buffer("MJPG".to_ascii_buffer()) # biCompression
	_file.store_32(_width * _height * 3) # biSizeImage
	_file.store_32(0) # biXPelsPerMeter
	_file.store_32(0) # biYPelsPerMeter
	_file.store_32(0) # biClrUsed
	_file.store_32(0) # biClrImportant

	# LIST sizes count the bytes after the size field (fourcc + sub-chunks).
	var strl_end := _file.get_position()
	_patch_size(strl_size_pos, strl_end - strl_size_pos - 4)
	var hdrl_end := _file.get_position()
	_patch_size(hdrl_size_pos, hdrl_end - hdrl_size_pos - 4)

	# LIST movi
	_file.store_buffer("LIST".to_ascii_buffer())
	_movi_list_pos = _file.get_position()
	_file.store_32(0) # movi size, patched in close()
	_movi_fourcc_pos = _file.get_position()
	_file.store_buffer("movi".to_ascii_buffer())


func _patch_size(size_pos: int, value: int) -> void:
	var end := _file.get_position()
	_file.seek(size_pos)
	_file.store_32(value)
	_file.seek(end)


## Add one JPEG frame. The frame is padded to an even byte count as RIFF needs.
func add_frame(jpeg_bytes: PackedByteArray) -> bool:
	if not _open or _file == null or jpeg_bytes.is_empty():
		return false
	var size := jpeg_bytes.size()
	_max_frame = maxi(_max_frame, size)
	var chunk_pos := _file.get_position()
	var offset := chunk_pos - _movi_fourcc_pos
	_file.store_buffer("00dc".to_ascii_buffer())
	_file.store_32(size)
	_file.store_buffer(jpeg_bytes)
	if size % 2 == 1:
		_file.store_8(0)
	_index.append({"offset": offset, "size": size})
	_frames += 1
	return true


## Write the index, patch sizes and close the file.
func close() -> bool:
	if not _open or _file == null:
		return false
	var movi_end := _file.get_position()
	# movi LIST size = bytes after the size field (fourcc + chunks).
	var movi_size := movi_end - _movi_list_pos - 4
	# idx1
	_file.store_buffer("idx1".to_ascii_buffer())
	_file.store_32(_index.size() * 16)
	for entry_variant: Variant in _index:
		var entry: Dictionary = entry_variant
		_file.store_buffer("00dc".to_ascii_buffer())
		_file.store_32(0x10) # AVIIF_KEYFRAME
		_file.store_32(int(entry["offset"]))
		_file.store_32(int(entry["size"]))
	var final_size := _file.get_position()
	# Patch sizes and header counts.
	_file.seek(4)
	_file.store_32(final_size - 8)
	_file.seek(_avih_max_bytes_pos)
	_file.store_32(_max_frame * _fps) # dwMaxBytesPerSec (upper bound)
	_file.seek(_avih_frames_pos)
	_file.store_32(_frames) # avih dwTotalFrames
	_file.seek(_avih_frames_pos + 12)
	_file.store_32(_max_frame) # avih dwSuggestedBufferSize (offset 28 in MainAVIHeader)
	_file.seek(_strh_length_pos)
	_file.store_32(_frames) # strh dwLength
	_file.seek(_strh_bufsize_pos)
	_file.store_32(_max_frame) # strh dwSuggestedBufferSize
	_file.seek(_movi_list_pos)
	_file.store_32(movi_size)
	_file.seek(final_size)
	_file.close()
	_file = null
	_open = false
	return true
