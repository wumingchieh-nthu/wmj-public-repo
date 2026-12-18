class_name Companion
extends Adult
## 同伴・沉睡的澤蜃（第二章）：和玩家同一種生物，所以直接繼承 Adult——身體、走路、潛沙全部沿用，
## 只是不由鍵盤操控，而是由族群（Flock）每幀決定往哪裡走（呼叫同一個 steer()，這就是多型）。
##
## 一生的狀態：
##   DORMANT  沉睡：埋在沙裡，只露出蓮瓣。被震動碰到就會醒來。
##   FOLLOW   跟隨：跟著領頭（玩家）走，和同伴保持距離、朝同一個方向。
##   LOST     走散：離領頭太遠，或被衝散之後，在原地附近慢慢徘徊，等待呼喚。
##   SCATTER  逃散：被湧浪、清除程序嚇到，往反方向逃一小段，之後變成走散。
##   PAD      站台：站在共鳴台上（合唱門），不跟著走。

signal woke(c: Companion)
signal lost(c: Companion)
signal rejoined(c: Companion)

enum State { DORMANT, FOLLOW, LOST, SCATTER, PAD }

const SIZE := 0.78            # 同伴比玩家小一點，畫面上容易分辨誰是領頭

var state := State.DORMANT
var home := Vector3.ZERO      # 走散時徘徊的中心
var pad: Node3D               # 站台時站的共鳴台
var _scatter_from := Vector3.ZERO
var _timer := 0.0
var _wander := Vector3.ZERO


func spawn(w: Habitat) -> void:
	super.spawn(w)
	display_name = "同伴"
	inner.scale = Vector3.ONE * SIZE
	bottom *= SIZE
	top *= SIZE
	radius *= SIZE
	collision_layer = 0                      # 同伴之間靠族群的「分離」保持距離，不用碰撞
	speed_mult = 1.3


## 沉睡在沙裡（關卡建好時呼叫）
func sleep_at(p: Vector3) -> void:
	reset_at(p)
	state = State.DORMANT
	burrow = 1.0
	lotus = 0.35
	glow = 0.35
	add_to_group("buried")
	_ground(1.0)


## 震動傳到這裡（Main 對 "buried" 群組呼叫）：醒來，加入族群
func on_quake(delay: float) -> void:
	if state != State.DORMANT:
		return
	remove_from_group("buried")
	await get_tree().create_timer(delay).timeout
	state = State.FOLLOW
	Burst.spawn(get_parent(), global_position + Vector3(0, 1.5, 0), Color(0.75, 0.85, 1.0, 0.8), 24, 2.4, 1.4, 0.07)
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "lotus", 1.0, 1.6)
	tw.tween_property(self, "glow", 1.0, 1.6)
	woke.emit(self)


## 被嚇到：往遠離 from 的方向逃
func scare(from: Vector3) -> void:
	if state == State.DORMANT or state == State.PAD:
		return
	state = State.SCATTER
	_scatter_from = from
	_timer = 2.5
	lost.emit(self)


## 被呼喚（玩家的低頻聲波傳到這裡）：回到族群
func call_back() -> void:
	if state == State.LOST or state == State.SCATTER:
		state = State.FOLLOW
		Burst.spawn(get_parent(), global_position + Vector3(0, 2.0, 0), Color(0.55, 0.65, 1.0, 0.8), 12, 1.6, 1.0, 0.06)
		rejoined.emit(self)


## 由族群每幀呼叫。desire：族群算出來的想走方向（長度 0..1）；leader_burrow：領頭潛沙的程度（跟著潛）
func think(dt: float, desire: Vector3, leader_burrow: float) -> void:
	match state:
		State.DORMANT:
			steer(dt, Vector3.ZERO, -1.0)
		State.PAD:
			var to := pad.global_position - global_position
			to.y = 0.0
			steer(dt, (to / 4.0).limit_length(0.6) if to.length() > 0.6 else Vector3.ZERO, -1.0 if leader_burrow > 0.5 else 0.0)
		State.SCATTER:
			var away := global_position - _scatter_from
			away.y = 0.0
			steer(dt, away.normalized() * 0.9, 0.0)
			_timer -= dt
			if _timer <= 0.0:
				state = State.LOST
				home = global_position
		State.LOST:
			# 在原地附近慢慢徘徊
			_timer -= dt
			if _timer <= 0.0:
				_timer = randf_range(3.0, 6.0)
				var a := randf() * TAU
				_wander = Vector3(cos(a), 0, sin(a)) * randf_range(0.0, 0.25)
			var back := home - global_position
			back.y = 0.0
			steer(dt, _wander + back * 0.02, 0.0)
		State.FOLLOW:
			steer(dt, desire, -1.0 if leader_burrow > 0.5 else 0.0)

