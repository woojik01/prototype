extends Node

## 외부 오디오 파일 없이 만드는 짧은 Near-Miss 확인음.
## 헤드리스 테스트에서는 오디오 드라이버를 열지 않고 파형 생성만 검증한다.

var _player: AudioStreamPlayer
var _stream: AudioStreamWAV


func _ready() -> void:
	_stream = make_stream()
	_player = AudioStreamPlayer.new()
	_player.stream = _stream
	_player.volume_db = -15.0
	add_child(_player)


func play(chain_value: int = 1) -> void:
	# CI의 headless 오디오 드라이버 경고와 무관하게 게임 로직은 계속 검증한다.
	if _player == null or DisplayServer.get_name() == "headless":
		return
	_player.pitch_scale = 1.0 + float(mini(maxi(chain_value - 1, 0), 6)) * 0.055
	_player.play()


func stream_data() -> PackedByteArray:
	return _stream.data if _stream != null else PackedByteArray()


static func make_stream() -> AudioStreamWAV:
	var sample_rate := 22050
	var duration := 0.16
	var sample_count := int(float(sample_rate) * duration)
	var bytes := PackedByteArray()
	bytes.resize(sample_count * 2)
	var phase := 0.0
	for index in sample_count:
		var t := float(index) / float(sample_rate)
		var progress := clampf(t / duration, 0.0, 1.0)
		var frequency := lerpf(620.0, 1680.0, progress)
		phase += TAU * frequency / float(sample_rate)
		var envelope := sin(PI * progress)
		var sample := (sin(phase) * 0.72 + sin(phase * 2.03) * 0.16) * envelope
		bytes.encode_s16(index * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = bytes
	return stream
