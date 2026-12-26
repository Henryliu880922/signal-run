"""合成 Signal Run 的中文和英文廣播。聲音是 Kokoro 82M v1.0（Apache 2.0），中文 zf_xiaoxiao，英文 af_heart。
用法：python3 make_voices.py <kokoro-multi-lang-v1_0 資料夾> <輸出資料夾>
需要 numpy 和 sherpa-onnx。中文要寫簡體，發音程式才讀得準。"""
import os, sys, wave
import numpy as np
import sherpa_onnx

MODEL, OUT = sys.argv[1], sys.argv[2]
RATE = 24000
VOICES = {"zh": (47, 0.95), "en": (3, 0.95)}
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


def speak(name, language, text):
    sid, speed = VOICES[language]
    made = tts.generate(text, sid=sid, speed=speed)
    x = np.array(made.samples)
    assert made.sample_rate == RATE
    # 去掉頭尾的空白，再加上車廂喇叭的感覺，和日文廣播一樣。
    loud = np.flatnonzero(np.abs(x) > .01 * np.abs(x).max())
    x = x[max(0, loud[0] - 600):loud[-1] + 2400]
    f = np.fft.rfft(x); hz = np.fft.rfftfreq(len(x), 1 / RATE)
    f *= np.clip((hz - 150) / 200, 0, 1) * np.clip((7500 - hz) / 2500, 0, 1)
    y = np.fft.irfft(f, len(x))
    y = np.concatenate([np.zeros(int(.35 * RATE)), y / np.abs(y).max() * .8])
    with wave.open(f"{OUT}/{language}_{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes((y * 32767).astype("<i2").tobytes())


for key, (zh, en) in STATIONS.items():
    for is_last in ([True] if ENDS[key] else [False, True]):
        tail = "_last" if is_last and not ENDS[key] else ""
        speak(f"next_{key}{tail}", "zh", f"下一站，{'终点站，' if is_last else ''}{zh}。")
        speak(f"arriving_{key}{tail}", "zh", f"即将抵达{'终点站，' if is_last else ''}{zh}，左侧开门。")
        speak(f"arrived_{key}{tail}", "zh", f"{zh}站到了。{'感谢您的搭乘。' if is_last else ''}")
        end = ", the final stop" if is_last else ""
        speak(f"next_{key}{tail}", "en", f"The next station is {en}{end}.")
        speak(f"arriving_{key}{tail}", "en", f"We will soon arrive at {en}{end}. The doors on the left side will open.")
        speak(f"arrived_{key}{tail}", "en", f"{en}.{' This is the final stop. Thank you for travelling with us.' if is_last else ''}")
speak("doors_closing", "zh", "车门即将关闭，请小心。")
speak("doors_closing", "en", "The doors are closing.")
os.remove(f"{OUT}/names.txt")
