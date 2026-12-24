#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["numpy", "opencv-python-headless"]
# ///
# Author: Erling Wulf Weinreich (0xWulf) <dev@0xwulf.dev>
# Description: Turn a still wallpaper into a seamless animated loop. Google Veo 3.1 makes the
#              motion (paid). Real-ESRGAN and the original wallpaper make it sharp (free, local).
# Modified: 2026-12-24
"""Turn a still wallpaper into a seamless animated loop.

  draft    Send the wallpaper to Veo 3.1 and save the clip. THIS COSTS MONEY.
  fetch    Collect a clip that was still running when "draft" stopped. No new charge.
  finish   Enlarge one or more clips, restore the wallpaper texture, close the loop. Free and local.
  check    Measure a finished loop against the wallpaper. Free and local.

"draft" reads GEMINI_API_KEY and GOOGLE_CLOUD_PROJECT from the environment. The key must be
allowed to use the Agent Platform (Vertex AI) API in a project with billing.
"""
import argparse, base64, hashlib, json, math, multiprocessing, os, shutil, subprocess, sys, tempfile, time
import urllib.error, urllib.request, zipfile
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import cv2
import numpy as np

MODELS = {"fast": "veo-3.1-fast-generate-001", "standard": "veo-3.1-generate-001"}
# US dollars per second without audio, as listed by Google in December 2026.
PRICES = {("fast", "720p"): 0.08, ("fast", "1080p"): 0.10,
          ("standard", "720p"): 0.20, ("standard", "1080p"): 0.20}
SIZES = {"720p": (1280, 720), "1080p": (1920, 1080)}
NEGATIVE = ("camera movement, zoom, pan, cuts, new objects, new characters, text, "
            "style change, photorealism")
ESRGAN_URL = ("https://github.com/xinntao/Real-ESRGAN/releases/download/v0.2.5.0/"
              "realesrgan-ncnn-vulkan-20220424-ubuntu.zip")
ESRGAN_SHA256 = "e5aa6eb131234b87c0c51f82b89390f5e3e642b7b70f2b9bbe95b6a285a40c96"
MAX_MB, MAX_SECONDS, MIN_PSNR, MAX_JUMP = 8, 20, 36.0, 1.5


def die(message):
    sys.exit(f"Error: {message}")


def need(*tools):
    for tool in tools:
        if not shutil.which(tool):
            die(f"{tool} is not installed")


def load_still(path, width, height):
    """Read the wallpaper and fill width x height, cropping the longer side."""
    image = cv2.imread(str(path))
    if image is None:
        die(f"cannot read the wallpaper: {path}")
    h, w = image.shape[:2]
    scale = max(width / w, height / h)
    size = (max(width, round(w * scale)), max(height, round(h * scale)))
    image = cv2.resize(image, size, interpolation=cv2.INTER_AREA if scale < 1 else cv2.INTER_LANCZOS4)
    x, y = (size[0] - width) // 2, (size[1] - height) // 2
    return image[y:y + height, x:x + width]


def probe(video):
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries",
         "stream=codec_type,width,height,r_frame_rate:format=duration", "-of", "json", str(video)],
        capture_output=True, text=True)
    if out.returncode:
        die(f"cannot read the video: {video}")
    data = json.loads(out.stdout)
    stream = next((s for s in data["streams"] if s["codec_type"] == "video"), None)
    if not stream:
        die(f"no video stream in {video}")
    return {"width": stream["width"], "height": stream["height"], "fps": stream["r_frame_rate"],
            "seconds": float(data["format"]["duration"]),
            "audio": any(s["codec_type"] == "audio" for s in data["streams"])}


# --- Veo -------------------------------------------------------------------------------------

def veo(model_path, verb, body):
    key = os.environ.get("GEMINI_API_KEY") or die("GEMINI_API_KEY is not set")
    request = urllib.request.Request(
        f"https://us-central1-aiplatform.googleapis.com/v1/{model_path}:{verb}",
        json.dumps(body).encode(), {"Content-Type": "application/json", "x-goog-api-key": key})
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        die(f"HTTP {error.code}: " + error.read().decode(errors="replace").replace(key, "[key]")[:800])
    except urllib.error.URLError as error:
        die(f"no connection to Google: {error.reason}")


def collect(operation, out, limit=600):
    """Wait for one Veo job and save its video. Never submits a new job."""
    model_path, start = operation.split("/operations/")[0], time.time()
    while time.time() - start < limit:
        state = veo(model_path, "fetchPredictOperation", {"operationName": operation})
        if state.get("done"):
            if "error" in state:
                die("Veo reported: " + json.dumps(state["error"])[:800])
            videos = state.get("response", {}).get("videos") or []
            if not videos or "bytesBase64Encoded" not in videos[0]:
                die("Veo returned no video. A safety filter can cause this: "
                    + json.dumps(state.get("response", {}))[:800])
            out.write_bytes(base64.b64decode(videos[0]["bytesBase64Encoded"]))
            print(f"Wrote {out}")
            return
        time.sleep(10)
    die(f"the job is still running. Collect it later with: animate-loop.py fetch {out}")


def picture(image):
    jpeg = cv2.imencode(".jpg", image, [cv2.IMWRITE_JPEG_QUALITY, 95])[1].tobytes()
    return {"bytesBase64Encoded": base64.b64encode(jpeg).decode(), "mimeType": "image/jpeg"}


def cmd_draft(a):
    prompt = a.prompt_file.read_text().strip() if a.prompt_file else (a.prompt or "").strip()
    if not prompt:
        die("give a prompt with --prompt or --prompt-file")
    if a.out.exists():
        die(f"{a.out} exists. Choose another name, because every draft costs money.")
    cost = PRICES[a.model, a.resolution] * a.seconds
    still = load_still(a.wallpaper, *SIZES[a.resolution])
    print(f"Model: {MODELS[a.model]}, {a.resolution}, {a.seconds} s, no audio\n"
          f"Ends on: {'anything' if a.open_end else a.last_frame or a.wallpaper}\n"
          f"Estimated cost: ${cost:.2f} (listed price, check your billing page)\nPrompt: {prompt}")
    if a.dry_run:
        print("[dry-run] Nothing was sent.")
        return
    project = a.project or os.environ.get("GOOGLE_CLOUD_PROJECT") or die(
        "set GOOGLE_CLOUD_PROJECT or use --project")
    if not a.yes:
        if not sys.stdin.isatty():
            die("add --yes to accept the cost")
        if input("Send it? Type yes: ").strip().lower() != "yes":
            die("cancelled")
    # The same picture as first and last frame is what makes the clip a loop.
    instance = {"prompt": prompt, "image": picture(still)}
    if not a.open_end:
        instance["lastFrame"] = picture(load_still(a.last_frame or a.wallpaper, *SIZES[a.resolution]))
    a.out.parent.mkdir(parents=True, exist_ok=True)
    path = f"projects/{project}/locations/us-central1/publishers/google/models/{MODELS[a.model]}"
    operation = veo(path, "predictLongRunning", {
        "instances": [instance],
        "parameters": {"aspectRatio": "16:9", "durationSeconds": a.seconds, "resolution": a.resolution,
                       "generateAudio": False, "sampleCount": 1, "negativePrompt": a.negative}})["name"]
    Path(f"{a.out}.op").write_text(operation)
    print("Sent. A clip usually takes one or two minutes.", flush=True)
    collect(operation, a.out)


def cmd_fetch(a):
    record = Path(f"{a.out}.op")
    if not record.is_file():
        die(f"no job record at {record}")
    collect(record.read_text().strip(), a.out)


# --- Finishing -------------------------------------------------------------------------------

def esrgan_dir():
    if os.environ.get("REALESRGAN_DIR"):
        folder = Path(os.environ["REALESRGAN_DIR"])
        return folder if (folder / "realesrgan-ncnn-vulkan").is_file() else die(
            f"realesrgan-ncnn-vulkan is not in {folder}")
    cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache")
    folder = cache / "omarchy-theme-extras" / "realesrgan"
    if (folder / "realesrgan-ncnn-vulkan").is_file():
        return folder
    print("Downloading Real-ESRGAN (47 MB) ...", flush=True)
    folder.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=folder.parent) as tmp:
        archive, unpacked = Path(tmp) / "esrgan.zip", Path(tmp) / "realesrgan"
        with urllib.request.urlopen(ESRGAN_URL, timeout=120) as response:
            archive.write_bytes(response.read())
        if hashlib.sha256(archive.read_bytes()).hexdigest() != ESRGAN_SHA256:
            die("the Real-ESRGAN download has the wrong checksum")
        with zipfile.ZipFile(archive) as z:
            z.extractall(unpacked)
        (unpacked / "realesrgan-ncnn-vulkan").chmod(0o755)
        unpacked.rename(folder)
    return folder


def smooth(x):
    return x * x * (3 - 2 * x)


def read(path):
    return cv2.imread(str(path)).astype(np.float32)


def movement(job):
    """Small map of how far a frame is from the first frame."""
    frame, first = job
    delta = np.abs(read(frame) - read(first)).max(2)
    return cv2.resize(cv2.GaussianBlur(delta, (0, 0), delta.shape[1] / 320), (640, 360), interpolation=cv2.INTER_AREA)


def rebuild(job):
    """Put the wallpaper texture back where nothing moves, then fade the end into the wallpaper."""
    big, big_first, still, moved, fade, size = job
    cv2.setNumThreads(2)
    still = load_still(still, *size).astype(np.float32)
    fit = lambda p: (lambda f: f if f.shape[1::-1] == size else
                     cv2.resize(f, size, interpolation=cv2.INTER_AREA))(read(p))
    keep = cv2.resize(smooth(np.clip((14 - moved) / 9, 0, 1)), size)[..., None]
    out = fit(big)
    out += (still - fit(big_first)) * keep
    out = out * (1 - fade) + still * fade
    return np.clip(out + 0.5, 0, 255).astype(np.uint8).tobytes()


def enlarge(clip, folder, engine, fade):
    """Split a clip into frames and double their size. Returns the small and the big frames."""
    small, big = folder / "small", folder / "big"
    small.mkdir(parents=True), big.mkdir()
    subprocess.run(["ffmpeg", "-v", "error", "-i", clip, "-fps_mode", "passthrough",
                    small / "%04d.png"], check=True)
    frames = sorted(small.iterdir())
    if len(frames) <= fade + 1:
        die(f"the clip is too short: {clip}")
    print(f"Enlarging {len(frames)} frames of {clip.name} ...", flush=True)
    run = subprocess.run([engine / "realesrgan-ncnn-vulkan", "-i", small, "-o", big, "-n",
                          "realesr-animevideov3", "-s", "2", "-m", engine / "models"],
                         capture_output=True, text=True)
    if run.returncode or len(list(big.iterdir())) != len(frames):
        die("Real-ESRGAN failed. It needs a GPU with Vulkan.\n" + run.stderr[-500:])
    return frames, [big / f.name for f in frames]


def feed(pool, stream, wallpaper, frames, big, fade, size):
    """Rebuild one clip and send its frames to the encoder."""
    count = len(frames)
    maps = np.stack(list(pool.map(movement, ((f, frames[0]) for f in frames))))
    # Average over neighbouring frames, or the texture flickers at moving edges.
    weights = np.exp(-0.5 * (np.arange(-5, 6) / 2.0) ** 2)
    weights /= weights.sum()
    padded = np.pad(maps, ((5, 5), (0, 0), (0, 0)), mode="edge")
    steady = sum(w * padded[i:i + count] for i, w in enumerate(weights))
    steady[0] = maps[0]
    jobs = [(big[i], big[0], wallpaper, steady[i],
             smooth(min(max((i - (count - 1 - fade)) / (fade + 1), 0), 1)), size) for i in range(count)]
    for i in range(0, count, 12):
        for data in pool.map(rebuild, jobs[i:i + 12]):
            stream.write(data)


def cmd_finish(a):
    need("ffmpeg", "ffprobe")
    infos = [probe(clip) for clip in a.clips]
    size = tuple(int(n) for n in a.res.split("x"))
    if len({info["fps"] for info in infos}) > 1:
        die("all clips need the same frame rate")
    if a.out.exists() and not a.force:
        die(f"{a.out} exists. Use --force to replace it.")
    if a.dry_run:
        for clip, info in zip(a.clips, infos):
            print(f"[dry-run] Clip {clip} ({info['width']}x{info['height']}, {info['seconds']:.1f} s)")
        print(f"[dry-run] Would write {a.out} at {a.res}, {sum(i['seconds'] for i in infos):.1f} s")
        return
    load_still(a.wallpaper, *size)
    engine = esrgan_dir()
    a.out.parent.mkdir(parents=True, exist_ok=True)
    part = a.out.with_name(a.out.stem + ".part.mp4")
    encoder = subprocess.Popen(
        ["ffmpeg", "-y", "-v", "error", "-f", "rawvideo", "-pix_fmt", "bgr24", "-s", a.res,
         "-framerate", infos[0]["fps"], "-i", "-",
         "-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p",
         "-c:v", "libx264", "-preset", "slow", "-crf", str(a.crf), "-g", "48",
         "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709",
         "-color_range", "tv", "-an", "-movflags", "+faststart", part], stdin=subprocess.PIPE)
    try:
        # "spawn", because forked workers hang after OpenCV has used threads in this process.
        with ProcessPoolExecutor(min(6, os.cpu_count() or 1),
                                 mp_context=multiprocessing.get_context("spawn")) as pool:
            for clip in a.clips:
                # Frames need up to 4 GB per clip, so they go next to the output, not in /tmp.
                with tempfile.TemporaryDirectory(dir=a.out.parent, prefix=".animate-loop-") as tmp:
                    frames, big = enlarge(clip, Path(tmp), engine, a.fade)
                    print("Rebuilding and encoding ...", flush=True)
                    feed(pool, encoder.stdin, a.wallpaper, frames, big, a.fade, size)
        encoder.stdin.close()
        if encoder.wait():
            die("ffmpeg could not write the loop")
        part.replace(a.out)
    finally:
        if encoder.poll() is None:
            encoder.kill()
            encoder.wait()
        part.unlink(missing_ok=True)
    print(f"Wrote {a.out}")
    if a.preview:
        a.preview.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", a.out, "-vf",
                        "fps=12,scale=768:-2:flags=lanczos", "-c:v", "libwebp", "-lossless", "0",
                        "-compression_level", "5", "-q:v", "65", "-loop", "0", "-an", a.preview], check=True)
        print(f"Wrote {a.preview} ({a.preview.stat().st_size / 1e6:.1f} MB)")
    if not check(a.wallpaper, a.out):
        sys.exit(1)


def psnr(a, b):
    error = float(np.mean((a.astype(np.float32) - b.astype(np.float32)) ** 2))
    return 99.0 if error == 0 else 10 * math.log10(255 ** 2 / error)


def check(wallpaper, loop):
    info, mb = probe(loop), loop.stat().st_size / 1e6
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(["ffmpeg", "-v", "error", "-i", loop, "-vf", "scale=640:-2", "-fps_mode",
                        "passthrough", f"{tmp}/s%04d.png"], check=True)
        small = sorted(Path(tmp).glob("s*.png"))
        subprocess.run(["ffmpeg", "-v", "error", "-i", loop, "-vf",
                        f"select='eq(n,0)+eq(n,{len(small) - 1})'", "-fps_mode", "passthrough",
                        f"{tmp}/e%d.png"], check=True)
        first, last = cv2.imread(f"{tmp}/e1.png"), cv2.imread(f"{tmp}/e2.png")
        start = read(small[0])
        moved = max(float(np.percentile(np.abs(read(f) - start), 99)) for f in small[::6])
        # A loop can restart in mid-movement. Then the restart must be a step like its neighbours.
        ends = [read(f) for f in small[-9:] + small[:9]]
        steps = [float(np.abs(b - a).mean()) for a, b in zip(ends, ends[1:])]
        jump = steps.pop(8) / max(max(steps), 0.01)
    still = load_still(wallpaper, info["width"], info["height"])
    rows = [("first frame matches the wallpaper", psnr(first, still), MIN_PSNR, "dB"),
            ("something moves", moved, 8, "levels")]
    good = True
    for name, value, limit, unit in rows:
        good &= value >= limit
        print(f"{'PASS' if value >= limit else 'FAIL'}  {name}: {value:.1f} {unit} (min {limit:g})")
    restart = psnr(last, first)
    for name, ok in ((f"restart of the loop: {restart:.1f} dB (min {MIN_PSNR:g}), or {jump:.1f} times "
                      f"the largest step around it (max {MAX_JUMP:g})", restart >= MIN_PSNR or jump <= MAX_JUMP),
                     (f"size {mb:.1f} MB (max {MAX_MB})", mb <= MAX_MB),
                     (f"length {info['seconds']:.1f} s (max {MAX_SECONDS})", info["seconds"] <= MAX_SECONDS),
                     ("no audio", not info["audio"])):
        good &= ok
        print(f"{'PASS' if ok else 'FAIL'}  {name}")
    print("Now look at it: mpv --loop", loop)
    return good


def cmd_check(a):
    need("ffmpeg", "ffprobe")
    if not check(a.wallpaper, a.loop):
        sys.exit(1)


def existing(value):
    path = Path(value)
    if not path.is_file():
        raise argparse.ArgumentTypeError(f"file not found: {value}")
    return path


def even_size(value):
    parts = value.split("x")
    if len(parts) != 2 or not all(p.isdigit() and int(p) >= 100 and int(p) % 2 == 0 for p in parts):
        raise argparse.ArgumentTypeError(f"invalid size: {value}")
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    p = sub.add_parser("draft", help="make a clip with Veo 3.1 (costs money)")
    p.add_argument("wallpaper", type=existing)
    p.add_argument("--out", type=Path, required=True, help="clip to write, for example draft1.mp4")
    p.add_argument("--prompt", help="what moves and what stays still")
    p.add_argument("--prompt-file", type=existing)
    end = p.add_mutually_exclusive_group()
    end.add_argument("--last-frame", type=existing, metavar="IMAGE",
                     help="end on this picture (default: the wallpaper)")
    end.add_argument("--open-end", action="store_true", help="let the clip end anywhere")
    p.add_argument("--negative", default=NEGATIVE, help="what must not happen")
    p.add_argument("--model", choices=MODELS, default="fast")
    p.add_argument("--resolution", choices=SIZES, default="720p")
    p.add_argument("--seconds", type=int, choices=(4, 6, 8), default=8)
    p.add_argument("--project", help="Google Cloud project (default: GOOGLE_CLOUD_PROJECT)")
    p.add_argument("--yes", action="store_true", help="accept the cost without a question")
    p.add_argument("--dry-run", action="store_true", help="show the cost and send nothing")
    p.set_defaults(run=cmd_draft)

    p = sub.add_parser("fetch", help="collect a clip that was still running")
    p.add_argument("out", type=Path, help="the --out name of the draft")
    p.set_defaults(run=cmd_fetch)

    p = sub.add_parser("finish", help="make the final loop from one or more clips")
    p.add_argument("wallpaper", type=existing)
    p.add_argument("clips", type=existing, nargs="+", metavar="clip",
                   help="one or more drafts, joined in this order")
    p.add_argument("--out", type=Path, required=True, help="for example backgrounds/loops/01-name.mp4")
    p.add_argument("--res", type=even_size, default="2560x1440",
                   help="for 3840x2160, use 1080p drafts (default: 2560x1440)")
    p.add_argument("--crf", type=int, choices=range(10, 36), metavar="10-35", default=19,
                   help="H.264 quality, lower is better and larger (default: 19)")
    p.add_argument("--fade", type=int, choices=range(0, 49), metavar="0-48", default=12,
                   help="frames that fade into the wallpaper at the end (default: 12)")
    p.add_argument("--preview", type=Path, help="also write a small looping WebP")
    p.add_argument("--force", action="store_true", help="replace an existing file")
    p.add_argument("--dry-run", action="store_true", help="change nothing")
    p.set_defaults(run=cmd_finish)

    p = sub.add_parser("check", help="measure a finished loop")
    p.add_argument("wallpaper", type=existing)
    p.add_argument("loop", type=existing)
    p.set_defaults(run=cmd_check)

    a = parser.parse_args()
    a.run(a)


if __name__ == "__main__":
    main()
