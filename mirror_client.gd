extends Node
## One bounded HTTPS request in flight. No input forwarding, no credential logging.
signal monitor_info(id: int, pixels: Vector2i)
signal monitor_frame(id: int, image: Image)
signal disconnected(reason: String)

var request: HTTPRequest
var endpoint := ""
var headers := PackedStringArray()
var ids: Array[int] = []
var cursor := 0
var pending := false
var next_request := 0.0
var querying_metadata := true

func _ready() -> void:
	var pair_path := OS.get_executable_path().get_base_dir().path_join("pair.json")
	if not FileAccess.file_exists(pair_path):
		disconnected.emit("Waiting for private pairing file")
		return
	var file := FileAccess.open(pair_path, FileAccess.READ)
	if not file or file.get_length() > 32768:
		disconnected.emit("Invalid pairing file")
		return
	var data: Variant = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		disconnected.emit("Invalid pairing file")
		return
	var url := str(data.get("url", ""))
	var token := str(data.get("token", ""))
	var cert := X509Certificate.new()
	var url_check := RegEx.new()
	url_check.compile("^https://[0-9]{1,3}(\\.[0-9]{1,3}){3}:47991$")
	var token_check := RegEx.new()
	token_check.compile("^[0-9A-F]{64}$")
	if not url_check.search(url) or not token_check.search(token) or cert.load_from_string(str(data.get("ca", ""))) != OK:
		disconnected.emit("Invalid pairing file")
		return
	endpoint = url
	headers = PackedStringArray(["Authorization: Bearer " + token, "Accept: image/jpeg, application/json"])
	request = HTTPRequest.new()
	request.use_threads = true
	request.timeout = 4.0
	request.body_size_limit = 8 * 1024 * 1024
	request.max_redirects = 0
	request.set_tls_options(TLSOptions.client(cert, "framerdc-host"))
	add_child(request)
	request.request_completed.connect(_completed)

func _process(delta: float) -> void:
	if not request or pending:
		return
	next_request -= delta
	if next_request > 0.0:
		return
	querying_metadata = ids.is_empty()
	var path := "/monitors" if querying_metadata else "/frame/%d" % ids[cursor]
	pending = true
	if request.request(endpoint + path, headers) != OK:
		_fail("Unable to start HTTPS request")

func _completed(result: int, code: int, _response_headers: PackedStringArray, body: PackedByteArray) -> void:
	pending = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("Connection unavailable (%d / %d)" % [result, code])
		return
	if querying_metadata:
		var list: Variant = JSON.parse_string(body.get_string_from_utf8())
		if not list is Array or list.is_empty() or list.size() > 3:
			_fail("Invalid monitor list")
			return
		var dimensions: Array[Vector2i] = []
		for entry in list:
			if not entry is Dictionary:
				_fail("Invalid monitor metadata")
				return
			var id := int(entry.get("id", -1))
			var width := int(entry.get("width", 0))
			var height := int(entry.get("height", 0))
			if id != dimensions.size() or width < 100 or width > 16384 or height < 100 or height > 16384:
				_fail("Invalid monitor dimensions")
				return
			dimensions.append(Vector2i(width, height))
		for i in range(dimensions.size()):
			ids.append(i)
			monitor_info.emit(i, dimensions[i])
		cursor = 0
		next_request = 0.0
		return
	var image := Image.new()
	if image.load_jpg_from_buffer(body) != OK or image.get_width() > 4096 or image.get_height() > 4096:
		_fail("Invalid desktop image")
		return
	monitor_frame.emit(ids[cursor], image)
	cursor = (cursor + 1) % ids.size()
	next_request = 0.12

func _fail(reason: String) -> void:
	pending = false
	ids.clear()
	cursor = 0
	next_request = 2.0
	disconnected.emit(reason)
