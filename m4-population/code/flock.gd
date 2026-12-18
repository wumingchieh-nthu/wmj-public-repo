class_name Flock
extends Node3D
## 族群（第二章）：管理一群同伴（Companion），讓牠們像一群生物一樣跟著領頭（玩家）移動。
## 每隻跟隨中的同伴，每幀把四種「想法」加在一起，決定往哪裡走（Reynolds 的 boids 群體行為）：
##   追隨 follow      朝領頭身後的位置走（每隻有自己的位置，排成鬆散的隊伍）
##   分離 separation  離其他同伴、領頭太近時往外推開（身體很大，不能疊在一起）
##   對齊 alignment   和附近同伴的前進方向一致
##   聚集 cohesion    往附近同伴的中心靠
## 另外：
##   離領頭超過 LOSE_DIST 就會走散（LOST），要用低頻聲波呼喚（call_at）才會回來
##   領頭潛沙時，跟隨中的同伴也跟著潛沙
##   scare_at() 會把附近的同伴嚇散（湧浪、清除程序）

signal changed                       # 族群組成改變（醒來、走散、回來）

const FOLLOW_DIST := 11.0            # 跟在領頭身後的距離
const SEPARATION := 7.5              # 小於這個距離就互相推開
const LOSE_DIST := 48.0              # 超過這個距離就走散
const CALL_RANGE := 55.0             # 低頻呼喚傳得到的距離

var leader: PlayerCreature
var members: Array[Companion] = []


## 在 pos 放一隻沉睡的同伴
func add_sleeper(world: Habitat, pos: Vector3) -> Companion:
	var c := Companion.new()
	add_child(c)
	c.spawn(world)
	c.sleep_at(pos)
	c.woke.connect(func(_c): changed.emit())
	c.lost.connect(func(_c): changed.emit())
	c.rejoined.connect(func(_c): changed.emit())
	members.append(c)
	return c


func count(state: int) -> int:
	var n := 0
	for c in members:
		if c.state == state:
			n += 1
	return n


func awake_count() -> int:
	return members.size() - count(Companion.State.DORMANT)


func following_count() -> int:
	return count(Companion.State.FOLLOW)


## 低頻聲波：叫回範圍內走散的同伴
func call_at(origin: Vector3) -> int:
	var n := 0
	for c in members:
		if (c.state == Companion.State.LOST or c.state == Companion.State.SCATTER) and c.global_position.distance_to(origin) < CALL_RANGE:
			c.call_back()
			n += 1
	return n


## 把 radius 內（沒有潛沙的）同伴嚇散
func scare_at(origin: Vector3, radius: float) -> int:
	var n := 0
	for c in members:
		if c.burrow < 0.6 and c.global_position.distance_to(origin) < radius:
			c.scare(origin)
			n += 1
	return n


func _physics_process(dt: float) -> void:
	if leader == null or not is_instance_valid(leader):
		return
	var lp := leader.global_position
	var lfwd := -leader.global_transform.basis.z
	lfwd.y = 0.0
	lfwd = lfwd.normalized() if lfwd.length() > 0.01 else Vector3.FORWARD
	var lright := Vector3(-lfwd.z, 0, lfwd.x)
	var followers: Array[Companion] = []
	for c in members:
		if c.state == Companion.State.FOLLOW:
			followers.append(c)
	for i in members.size():
		var c := members[i]
		var desire := Vector3.ZERO
		if c.state == Companion.State.FOLLOW:
			var p := c.global_position
			if Vector2(p.x - lp.x, p.z - lp.z).length() > LOSE_DIST:
				c.state = Companion.State.LOST
				c.home = p
				c.lost.emit(c)
			else:
				desire = _boids(c, followers.find(c), followers, lp, lfwd, lright)
		var lb := 0.0
		if leader is Adult:
			lb = (leader as Adult).burrow
		c.think(dt, desire, lb)


func _boids(c: Companion, slot: int, followers: Array[Companion], lp: Vector3, lfwd: Vector3, lright: Vector3) -> Vector3:
	var p := c.global_position
	# 追隨：每隻在領頭身後有自己的位置（交錯排成兩列）
	var row := slot / 2 + 1
	var side := -1.0 if slot % 2 == 0 else 1.0
	var target := lp - lfwd * (FOLLOW_DIST * row * 0.8) + lright * side * 5.0
	var to := target - p
	to.y = 0.0
	var follow := to / 12.0                  # 越遠越想追上（到了就停）
	# 分離、對齊、聚集
	var sep := Vector3.ZERO
	var align := Vector3.ZERO
	var center := Vector3.ZERO
	var n := 0
	for o in followers:
		if o == c:
			continue
		var d := p - o.global_position
		d.y = 0.0
		var dist := d.length()
		if dist < SEPARATION and dist > 0.01:
			sep += d.normalized() * (SEPARATION - dist) / SEPARATION
		if dist < 25.0:
			align += Vector3(o.velocity.x, 0, o.velocity.z)
			center += o.global_position
			n += 1
	var dl := p - lp
	dl.y = 0.0
	if dl.length() < SEPARATION and dl.length() > 0.01:
		sep += dl.normalized() * (SEPARATION - dl.length()) / SEPARATION * 1.5
	var desire := follow * 1.0 + sep * 1.6
	if n > 0:
		desire += (align / n) / Adult.SPEED * 0.25
		var coh := center / n - p
		coh.y = 0.0
		desire += coh / 40.0 * 0.3
	return desire.limit_length(1.0)
