"""合成 Signal Run 的行車聲音，全部由程式產生，沒有用到別人的錄音。
用法：python3 make_sounds.py <輸出資料夾>"""
import sys, wave
import numpy as np

RATE = 32000
rng = np.random.default_rng(7)


def save(name, x, peak):
    x = x / np.abs(x).max() * peak
    with wave.open(f"{sys.argv[1]}/{name}.wav", "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def noise(seconds, points):
    """用頻率曲線塑形的噪音，頭尾自然相接，可以無縫循環。"""
    n = int(seconds * RATE)
    f = np.fft.rfftfreq(n, 1 / RATE)
    hz, db = zip(*points)
    gain = 10 ** (np.interp(np.log10(np.maximum(f, 1)), np.log10(hz), db) / 20)
    gain[0] = 0
    return np.fft.irfft(gain * np.exp(2j * np.pi * rng.random(len(f))), n)


def tones(seconds, parts):
    t = np.arange(int(seconds * RATE)) / RATE
    return sum(a * np.sin(2 * np.pi * f * t + p) for f, a, p in parts)


def unit(x):
    return x / np.sqrt(np.mean(x ** 2))


def envelope(seconds, attack, decay, release=0.03):
    t = np.arange(int(seconds * RATE)) / RATE
    return np.minimum(t / attack, 1) * np.exp(-np.maximum(t - attack, 0) / decay) * np.minimum((seconds - t) / release, 1)


# 馬達和齒輪：基準音高對應 40 km/h，遊戲裡跟著車速升降。
save("motor_loop", tones(2, [(240, 1, 0), (240.5, .18, 1), (480, .7, 2), (720, .45, .5), (960, .3, 1.1),
                             (1200, .16, 2), (1680, .1, .3)]) + .10 * unit(noise(2, [(100, -30), (400, 0), (1500, -6), (4000, -40), (16000, -80)])), .5)
# 變頻器：起步和快停時最明顯的電子音，基準 600 Hz。
save("inverter_loop", tones(2, [(600, 1, 0), (560, .45, 1), (640, .45, 2), (1200, .4, .4), (1160, .2, 1.4),
                                (1240, .2, 2.4), (1800, .2, .9), (2400, .08, 0)]), .5)
# 車輪滾動和風聲。
save("rolling_loop", noise(3, [(40, -20), (90, 0), (300, -4), (900, -12), (3000, -24), (9000, -44), (16000, -70)]), .6)
# 閘瓦摩擦。
rub = unit(noise(2, [(200, -30), (900, -10), (1800, 0), (3200, -4), (6000, -18), (16000, -50)]))
save("brake_loop", rub + .5 * tones(2, [(1730, 1, 0), (1733, .8, 1), (2610, .5, 2)]), .5)
# 放鬆煞車時的排氣，嘶一聲漸弱。
air = [(200, -34), (900, -14), (2500, -3), (5000, 0), (9000, -4), (16000, -16)]
save("air_release", unit(noise(1.3, air)) * envelope(1.3, .02, .32), .7)
# 加重煞車時短促的進氣。
save("air_apply", unit(noise(.4, [(200, -30), (700, -6), (1800, 0), (4000, -8), (16000, -34)])) * envelope(.4, .015, .11), .6)
# 緊急煞車：一次排光，開頭有撞擊聲。
dump = unit(noise(2.2, [(80, -14), (400, -4), (1500, 0), (5000, -1), (16000, -16)])) * envelope(2.2, .006, .6)
save("air_emergency", dump, .85)


def click(seconds, parts, burst):
    t = np.arange(int(seconds * RATE)) / RATE
    body = sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t / d) for f, a, d in parts)
    hit = unit(noise(seconds, [(200, -20), (1500, 0), (6000, -6), (16000, -24)])) * np.exp(-t / burst)
    return (body + .7 * hit) * np.minimum(t / .0006, 1) * np.minimum((seconds - t) / .01, 1)


# 把手換一段：輕的「喀」。
save("notch_click", click(.09, [(1450, .7, .010), (620, .8, .016), (2700, .3, .006)], .005), .6)
# 切換方向：較重的兩段「喀嚓」。
first, second = click(.22, [(420, 1, .028), (980, .5, .014)], .008), click(.22, [(300, 1.2, .04), (760, .6, .02)], .011)
gap = int(.075 * RATE)
clunk = np.zeros(gap + len(second)); clunk[:len(first)] += .7 * first; clunk[gap:] += second
save("reverser_clunk", clunk, .75)

# 車輪過鋼軌接縫，一個輪子一聲「噠」。
save("rail_joint", click(.16, [(170, 1.2, .030), (430, .7, .016), (1100, .25, .007)], .006), .7)
# 彎道：輪緣磨鋼軌的高音，忽大忽小。
t = np.arange(4 * RATE) / RATE
sway = .55 + .25 * np.sin(2 * np.pi * .5 * t) + .2 * np.sin(2 * np.pi * 1.25 * t + 1)
save("curve_loop", sway * tones(4, [(2150, 1, 0), (2157, .7, 1), (3225, .35, 2), (2890, .25, .4)])
     + .5 * unit(noise(4, [(300, -30), (1500, -8), (2600, 0), (5000, -10), (16000, -50)])), .5)
# 雨打在車頂和玻璃上：底層沙沙聲加上零星雨滴。
rain = unit(noise(4, [(100, -24), (500, -8), (2000, 0), (6000, -3), (16000, -18)]))
for _ in range(260):
    drop = click(.03, [(rng.uniform(900, 2600), 1, .004)], .003) * rng.uniform(.5, 2.2)
    at = rng.integers(len(rain))
    rain[(at + np.arange(len(drop))) % len(rain)] += drop
save("rain_loop", rain, .6)

# 雨刷：橡膠刮過玻璃的「唰」，到底時輕輕一聲。
swipe = unit(noise(.75, [(120, -26), (400, -8), (1100, 0), (2600, -9), (7000, -26), (16000, -50)])) * np.sin(np.pi * np.linspace(0, 1, int(.75 * RATE))) ** 1.5
stop = click(.12, [(210, 1, .022), (520, .4, .012)], .006)
swipe[-len(stop):] += .8 * stop
save("wiper", swipe * np.minimum(np.arange(len(swipe))[::-1] / (.01 * RATE), 1), .5)


def bell(notes, seconds):
    out = np.zeros(int(seconds * RATE))
    for start, hz in notes:
        t = np.arange(len(out) - int(start * RATE)) / RATE
        out[-len(t):] += sum(a * np.sin(2 * np.pi * hz * k * t) * np.exp(-t / d) for k, a, d in
                             [(1, 1, .28), (2.76, .35, .12), (5.4, .12, .05)]) * np.minimum(t / .001, 1)
    return out * np.minimum(np.arange(len(out))[::-1] / (.02 * RATE), 1)


# 前方號誌變化：轉好是往上兩聲，變嚴是往下兩聲。
save("signal_better", bell([(0, 1047), (.16, 1397)], 1.2), .6)
save("signal_worse", bell([(0, 1175), (.2, 784)], 1.2), .6)

# 平交道警報：兩個音高交替的「噹噹」聲。
bell_hit = lambda hz: sum(a * np.sin(2 * np.pi * hz * k * np.arange(int(.42 * RATE)) / RATE) * np.exp(-np.arange(int(.42 * RATE)) / RATE / d)
                          for k, a, d in [(1, 1, .16), (1.48, .5, .10), (2.41, .3, .06), (3.9, .12, .03)])
pair = np.concatenate([bell_hit(702), bell_hit(660)])
pair *= np.minimum(np.arange(len(pair)) % len(bell_hit(702)) / 40, 1)
save("crossing_loop", np.tile(pair, 2), .6)
# 對向列車交會：低沉的隆隆聲和風切聲。
save("passing_loop", noise(3, [(40, -12), (110, 0), (350, -2), (1200, -8), (4000, -18), (16000, -50)]) *
     (1 + .35 * np.sin(2 * np.pi * 4 * np.arange(3 * RATE) / RATE)), .7)
# 車門：氣壓聲加上滑動，最後碰一聲。
slide = unit(noise(1.5, [(150, -16), (500, -4), (1500, 0), (5000, -8), (16000, -30)])) * envelope(1.5, .05, .6)
thud = click(.25, [(120, 1.4, .05), (260, .7, .03)], .012)
opened = .5 * slide.copy(); opened[int(1.2 * RATE):int(1.2 * RATE) + len(thud)] += thud * .6
save("door_open", opened, .6)
closed = np.zeros(int(4.7 * RATE)); chime = bell([(0, 1319), (.35, 1047), (.9, 1319), (1.25, 1047)], 2.2)
closed[:len(chime)] += .8 * chime; at = int(2.3 * RATE); closed[at:at + len(slide)] += .5 * slide
at = int(4.3 * RATE); closed[at:at + len(thud)] += 1.1 * thud
save("door_close", closed, .6)

# 廣播：Open JTalk 合成，聲音檔 HTS Voice "Mei"（名古屋工業大學，CC BY 3.0）。
import pyopenjtalk
melody = bell([(0, 784), (.28, 988), (.56, 1175), (.84, 1568)], 1.9)


def speak(text):
    x, rate = pyopenjtalk.tts(text)
    f = np.fft.rfft(x); hz = np.fft.rfftfreq(len(x), 1 / rate)
    # 車廂喇叭的感覺：去掉太低和太高的頻率。
    f *= np.clip((hz - 150) / 200, 0, 1) * np.clip((7500 - hz) / 2500, 0, 1)
    y = np.fft.irfft(f, len(x))
    n = int(len(y) * RATE / rate)
    return unit(np.interp(np.arange(n) * rate / RATE, np.arange(len(y)), y))


def announce(name, text, with_melody):
    voice = speak(text)
    save(name, np.concatenate([unit(melody) * .8, voice]) if with_melody else voice, .8)


announce("next_hashimoto", "次は、橋本、橋本です。", True)
announce("next_takahama", "次は、終点、高浜、高浜です。", True)
announce("arriving_hashimoto", "まもなく、橋本、橋本です。お出口は、左側です。", True)
announce("arriving_takahama", "まもなく、終点、高浜、高浜です。お出口は、左側です。", True)
announce("arrived_hashimoto", "橋本、橋本です。ご乗車、ありがとうございます。", False)
announce("arrived_takahama", "高浜、高浜、終点です。ご乗車、ありがとうございました。", False)
announce("next_kitayama", "次は、終点、北山、北山です。", True)
announce("arriving_kitayama", "まもなく、終点、北山、北山です。お出口は、左側です。", True)
announce("arrived_kitayama", "北山、北山、終点です。ご乗車、ありがとうございました。", False)
announce("next_hashimoto_last", "次は、終点、橋本、橋本です。", True)
announce("arriving_hashimoto_last", "まもなく、終点、橋本、橋本です。お出口は、左側です。", True)
announce("arrived_hashimoto_last", "橋本、橋本、終点です。ご乗車、ありがとうございました。", False)
announce("doors_closing", "ドアが閉まります。ご注意ください。", False)
# 月台人聲：好幾段倒放的語音疊在一起，聽得出有人說話，但聽不出內容。
crowd = np.zeros(6 * RATE)
for text in ["今日はどこへ行きましょうか", "電車がまいります、お待ちください", "お昼ごはんは何にしますか", "明日の天気は晴れだそうです"]:
    voice = speak(text)[::-1]
    for _ in range(4):
        speed = rng.uniform(.8, 1.25)
        part = np.interp(np.arange(0, len(voice), speed), np.arange(len(voice)), voice)
        crowd[(rng.integers(len(crowd)) + np.arange(len(part))) % len(crowd)] += part * rng.uniform(.4, 1)
save("crowd_loop", unit(crowd) + .3 * unit(noise(6, [(100, -10), (400, 0), (2000, -8), (8000, -30)])), .6)

# 空氣壓縮機：低沉的馬達聲加上活塞的節奏。
beat = 1 + .45 * tones(2, [(9, 1, 0), (18, .4, 1)])
save("compressor_loop", beat * (tones(2, [(49, .8, 0), (98, 1, .6), (147, .55, 1.2), (196, .3, .2), (294, .15, 2)]) + .35 * unit(noise(2, [(60, -20), (300, 0), (1200, -8), (5000, -30)]))), .55)
# 故障蜂鳴器：短短的兩聲，和 ATS 的鈴聲分得開。
tone = tones(.16, [(620, 1, 0), (1240, .5, .4), (1860, .28, 1), (2480, .12, 2)]) * envelope(.16, .006, .5, .02)
gap = np.zeros(int(.1 * RATE))
save("fault", np.concatenate([tone, gap, tone, gap, tone]), .5)
# 隧道裡的回音：低沉的轟隆聲，偶爾忽大忽小。
rng = np.random.default_rng(21)
save("tunnel_loop", noise(4, [(40, -8), (90, 0), (220, -3), (600, -10), (1500, -20), (4000, -34), (16000, -60)]) *
     (1 + .18 * np.sin(2 * np.pi * np.arange(4 * RATE) / RATE) + .1 * np.sin(2 * np.pi * 3 * np.arange(4 * RATE) / RATE)), .7)
