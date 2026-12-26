"""合成 Signal Run 的中文和英文廣播。英文是 Kokoro 82M v1.0 的 af_heart，中文是 v1.1-zh 的第 5 號聲音，都是 Apache 2.0。
用法：python3 make_voices.py <kokoro-multi-lang-v1_0 資料夾> <kokoro-multi-lang-v1_1 資料夾> <輸出資料夾> [zh|en]
需要 numpy、onnxruntime 和 sherpa-onnx。中文要寫簡體，發音表才查得到。
中文用 / 分詞，字後面的數字改聲調（一2、请2 是變調）。沒有分詞和變調時，音調會很奇怪。"""
import os, re, sys, wave
import numpy as np
import onnxruntime
import sherpa_onnx

MODEL, MODEL_ZH, OUT = sys.argv[1:4]
WANTED = sys.argv[4:] or ["zh", "en"]
RATE = 24000
VOICES = {"zh": (5, 0.95), "en": (3, 0.95)}
STATIONS = {"kitayama": ("北山", "Kitayama"), "hashimoto": ("桥本", "Hashimoto"), "takahama": ("高滨", "Takahama")}
ENDS = {"kitayama": True, "hashimoto": False, "takahama": True}

# 英文字典裡沒有日本站名，不加的話會整個跳過不唸。
NAMES = {"kitayama": "k ˌ i t ə j ˈ ɑ m ə", "hashimoto": "h ˌ ɑ ʃ i m ˈ O T O", "takahama": "t ˌ ɑ k ə h ˈ ɑ m ə"}
with open(f"{OUT}/names.txt", "w") as extra:
    extra.writelines(f"{name} {sounds}\n" for name, sounds in NAMES.items())

tts = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(
    kokoro=sherpa_onnx.OfflineTtsKokoroModelConfig(
        model=f"{MODEL}/model.onnx", voices=f"{MODEL}/voices.bin", tokens=f"{MODEL}/tokens.txt",
        data_dir=f"{MODEL}/espeak-ng-data", dict_dir=f"{MODEL}/dict",
        lexicon=f"{OUT}/names.txt,{MODEL}/lexicon-us-en.txt,{MODEL}/lexicon-zh.txt"), num_threads=4),
    rule_fsts=f"{MODEL}/number-zh.fst"))


tokens = {line.rstrip("\n").rsplit(" ", 1)[0]: int(line.rsplit(" ", 1)[1]) for line in open(f"{MODEL_ZH}/tokens.txt")}
sounds_of = {}
for line in open(f"{MODEL_ZH}/lexicon-zh.txt"):
    word, *sounds = line.split()
    if len(word) == 1:
        sounds_of.setdefault(word, sounds)
chinese = onnxruntime.InferenceSession(f"{MODEL_ZH}/model.onnx")
styles = np.fromfile(f"{MODEL_ZH}/voices.bin", "<f4").reshape(-1, 510, 1, 256)


def say_chinese(text, voice, speed):
    ids = []
    for char, tone in re.findall(r"(.)(\d?)", text):
        sounds = list(sounds_of.get(char, [{"，": ",", "。": "."}.get(char, char)]))
        if tone:
            sounds[-1] = tone
        ids += [tokens[sound] for sound in sounds]
    return chinese.run(None, {"tokens": np.array([[0] + ids + [0]], "int64"), "style": styles[voice, len(ids)],
                              "speed": np.array([speed], "f4")})[0].reshape(-1)


def say_english(text, voice, speed):
    made = tts.generate(text, sid=voice, speed=speed)
    assert made.sample_rate == RATE
    return np.array(made.samples)


def speak(name, language, text):
    if language not in WANTED:
        return
    x = (say_chinese if language == "zh" else say_english)(text, *VOICES[language])
    # 去掉頭尾的空白，再加上車廂喇叭的感覺，和日文廣播一樣。
    loud = np.flatnonzero(np.abs(x) > .01 * np.abs(x).max())
    x = x[max(0, loud[0] - 600):loud[-1] + 2400]
    # 中文的ㄑ、ㄒ靠高音分辨，所以多留一些。
    top = 10000 if language == "zh" else 7500
    f = np.fft.rfft(x); hz = np.fft.rfftfreq(len(x), 1 / RATE)
    f *= np.clip((hz - 150) / 200, 0, 1) * np.clip((top - hz) / 2500, 0, 1)
    y = np.fft.irfft(f, len(x))
    y = np.concatenate([np.zeros(int(.35 * RATE)), y / np.abs(y).max() * .8])
    with wave.open(f"{OUT}/{language}_{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes((y * 32767).astype("<i2").tobytes())


for key, (zh, en) in STATIONS.items():
    for is_last in ([True] if ENDS[key] else [False, True]):
        tail = "_last" if is_last and not ENDS[key] else ""
        speak(f"next_{key}{tail}", "zh", f"下/一2站，{'终点站，' if is_last else ''}{zh}。")
        speak(f"arriving_{key}{tail}", "zh", f"即将/抵达{'/终点站，' if is_last else '/'}{zh}，左侧/开门。")
        speak(f"arrived_{key}{tail}", "zh", f"{zh}站/，到了。{'感谢/您的/搭乘。' if is_last else ''}")
        end = ", the final stop" if is_last else ""
        speak(f"next_{key}{tail}", "en", f"The next station is {en}{end}.")
        speak(f"arriving_{key}{tail}", "en", f"We will soon arrive at {en}{end}. The doors on the left side will open.")
        speak(f"arrived_{key}{tail}", "en", f"{en}.{' This is the final stop. Thank you for travelling with us.' if is_last else ''}")
speak("doors_closing", "zh", "车门/即将/关闭，请2/小心。")
speak("doors_closing", "en", "The doors are closing.")
os.remove(f"{OUT}/names.txt")
