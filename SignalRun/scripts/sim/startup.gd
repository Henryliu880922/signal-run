class_name Startup
extends RefCounted
## 冷車啟動、收車和排除故障的步驟。只看列車現在的狀態決定哪些做完了，先後順序不同也可以。

enum Step { BREAKERS_ON, PANTOGRAPH_UP, AIR, ROOM_LIGHT_ON, HEADLIGHT_ON, FORWARD, NEUTRAL, HEADLIGHT_OFF, ROOM_LIGHT_OFF, PANTOGRAPH_DOWN, BREAKERS_OFF, STOP_LEAK, CLOSE_AGAIN, HEADLIGHT_RESET }

const START: Array[Step] = [Step.BREAKERS_ON, Step.PANTOGRAPH_UP, Step.AIR, Step.ROOM_LIGHT_ON, Step.HEADLIGHT_ON, Step.FORWARD]
const SHUTDOWN: Array[Step] = [Step.NEUTRAL, Step.HEADLIGHT_OFF, Step.ROOM_LIGHT_OFF, Step.PANTOGRAPH_DOWN, Step.BREAKERS_OFF]
## 每一步的名稱，和輪到它時要怎麼做。
const TEXTS := {
	Step.BREAKERS_ON: ["打開斷路器", "點前窗上方 10 到 35 那一排，六個會一起打開"],
	Step.PANTOGRAPH_UP: ["升起集電弓", "點前窗上方的「集電弓」，等它碰到架線"],
	Step.AIR: ["等空氣壓力", "壓縮機正在打氣，壓力夠了煞車才能鬆開"],
	Step.ROOM_LIGHT_ON: ["打開室內燈", "點前窗上方的「室內燈」"],
	Step.HEADLIGHT_ON: ["打開前燈", "點前窗上方的「前燈」"],
	Step.FORWARD: ["方向切到 F", "點右邊的「F 前進」，然後把把手往上推就能出發"],
	Step.NEUTRAL: ["方向切到 N", "點右邊的「N 空檔」"],
	Step.HEADLIGHT_OFF: ["關前燈", "點前窗上方的「前燈」"],
	Step.ROOM_LIGHT_OFF: ["關室內燈", "點前窗上方的「室內燈」"],
	Step.PANTOGRAPH_DOWN: ["降下集電弓", "點前窗上方的「集電弓」"],
	Step.BREAKERS_OFF: ["關掉斷路器", "點前窗上方 10 到 35 那一排"],
	Step.STOP_LEAK: ["等列車停下來", "空氣不夠，煞車自己拉緊了。停下來後會關掉漏氣的管路"],
	Step.CLOSE_AGAIN: ["再關一次車門", "車門夾到東西又打開了。等全開後，再按一次關門"],
	Step.HEADLIGHT_RESET: ["重新打開前燈", "點前窗上方的「前燈」"],
}


static func is_done(step: Step, session: DriveSession, is_room_lit: bool, is_headlight_on: bool) -> bool:
	match step:
		Step.BREAKERS_ON: return session.power.is_battery_on
		Step.PANTOGRAPH_UP: return session.power.has_contact()
		Step.AIR: return session.power.is_air_ready()
		Step.ROOM_LIGHT_ON: return is_room_lit
		Step.HEADLIGHT_ON: return is_headlight_on
		Step.FORWARD: return session.train.direction == TrainSim.FORWARD
		Step.NEUTRAL: return session.train.direction == TrainSim.NEUTRAL
		Step.HEADLIGHT_OFF: return not is_headlight_on
		Step.ROOM_LIGHT_OFF: return not is_room_lit
		Step.PANTOGRAPH_DOWN: return not session.power.is_raised
		Step.BREAKERS_OFF: return not session.power.is_battery_on
		Step.STOP_LEAK: return not session.power.is_leaking
		Step.CLOSE_AGAIN: return session.platform.is_closed()
		_: return not session.faults.is_headlight_dead
