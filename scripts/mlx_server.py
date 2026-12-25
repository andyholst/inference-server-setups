#!/usr/bin/env python3
"""mlx-server — list what is in ~/models, say whether THIS mlx-lm can load it, serve the pick.

Installed by inference-server-setups/scripts/setup-mlx-server.sh; the shim it writes to
~/.local/bin/mlx-server pins the omarchy-mlx interpreter (~/.local/share/mlx-omarchy/venv) and runs
this file with it. The curated MLX presets live in mlx/model-presets.json (installed to
~/.local/share/mlx-server/model-presets.json).

    mlx-server --list                every model directory under ~/models: state, arch, mlx-lm support
    mlx-server --presets [PATTERN]   the curated MLX presets: id, family, model_type, engine, quant,
                                     size, context, and which ones are READY on disk
    mlx-server --support [PATTERN]   the model_types the installed mlx-lm implements (from its own tree)
    mlx-server --check               engine/venv versions, GPU device, model types that must import
    mlx-server --params [TARGET]     print the default serve parameter list (128K context) + command and exit
    mlx-server                       picker (fzf, then gum, then a number) and serve the pick; from a
                                     terminal a strata-launch-style screen shows the default parameters —
                                     Enter serves the defaults (128K), or choose "change context" /
                                     "edit all parameters" (context, prefill step, weights, prompt cache,
                                     host, port); MLX_PICKER=fzf|gum|plain selects the menu backend
    mlx-server <preset|dir|hf-repo> [--ctx 128k|256k|512k|1m] [--edit] [flags]
                                     serve that model through the omarchy-mlx admission server (fallback:
                                     mlx_lm server); every other flag goes to the server

The default serve parameter list is 128K context: --context 131072 --prefill-step-size 128
--prompt-cache-size 0 --host 127.0.0.1 --port 8090 plus --weights-gib from the preset/pack. From a
terminal the launch menu opens (Enter serves the defaults); --ctx/--context sets the context directly
without a menu, --edit walks every parameter, --params prints the list and command, --no-prompt skips
the menu (scripts get the defaults).

Support is decided by the engine, not by a list in a README: the model_type in a pack's config.json is
resolved through mlx-lm's own MODEL_REMAPPING and then the module is imported. A pack whose module is
absent is reported `no` and cannot be served by this build.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

PY = os.environ.get("MLX_SERVER_PY") or sys.executable
PYLIB = os.environ.get("MLX_SERVER_PYLIB") or os.path.join(
    os.environ.get("MLX_SERVER_PREFIX", str(Path.home() / ".local/share/mlx-server")), "pylib"
)
ICD = os.environ.get("MLX_SERVER_ICD", "")
MODELS = Path(os.environ.get("MODELS_DIR") or Path.home() / "models")
DEFAULT_PORT = int(os.environ.get("MLX_SERVER_PORT") or 8090)
MLX_MODELS = MODELS / "mlx"
CTX_TIERS = [(131072, "128K"), (262144, "256K"), (524288, "512K"), (1048576, "1M")]
DEFAULT_CTX = int(os.environ.get("MLX_CONTEXT") or 131072)       # 128K, the default parameter list
DEFAULT_PREFILL_STEP = int(os.environ.get("MLX_PREFILL_STEP_SIZE") or 128)


def parse_ctx(value) -> int:
    """131072, '131072', '128k', '256K', '512k', '1m' -> token count."""
    if isinstance(value, int):
        n = value
    else:
        s = str(value or "").strip().lower().replace("_", "").replace(",", "")
        if not s:
            return DEFAULT_CTX
        mult = 1
        if s.endswith("k"):
            mult, s = 1024, s[:-1]
        elif s.endswith("m"):
            mult, s = 1048576, s[:-1]
        try:
            n = int(float(s) * mult)
        except ValueError:
            raise argparse.ArgumentTypeError(f"bad context {value!r}: use e.g. 128k, 256k, 512k, 1m or tokens")
    if n < 512:
        raise argparse.ArgumentTypeError(f"context {n} is too small")
    return n


def ctx_label(n: int) -> str:
    for tokens, label in CTX_TIERS:
        if tokens == n:
            return label
    return f"{n // 1024}K" if n % 1024 == 0 else str(n)


def preset_for_model(model) -> dict | None:
    """The preset row for a preset id or a resolved ~/models/mlx/<id> path."""
    if not model:
        return None
    row = preset_by_id(str(model))
    if row is not None:
        return row
    try:
        p = Path(model).resolve()
        for r in load_presets():
            if preset_dir(r).resolve() == p:
                return r
    except Exception:
        pass
    return None


def weights_gib_for(model: Path | str | None, row: dict | None, override: float | None = None) -> float | None:
    if override is not None:
        return float(override)
    if row and row.get("size_gb"):
        return float(row["size_gb"]) * 1e9 / 2**30
    if model and Path(model).exists():
        p = Path(model)
        saf = sum(f.stat().st_size for f in p.glob("*.safetensors"))
        if not saf:
            saf = dir_size(p)
        return saf / 2**30
    return None


def omarchy_serve_available() -> bool:
    if "__omarchy_serve__" not in _cache:
        rc, _out = _run("import mlx_omarchy_serve")
        _cache["__omarchy_serve__"] = "1" if rc == 0 else ""
    return bool(_cache["__omarchy_serve__"])


def build_serve_argv(model: str, ctx: int, prefill: int, weights_gib: float | None,
                     host: str, port: int, prompt_cache: int = 0,
                     passthrough: list[str] | None = None) -> list[str]:
    """The admitted omarchy-mlx serve argv (or the plain mlx_lm server fallback)."""
    extra = list(passthrough or [])
    if omarchy_serve_available():
        argv = [PY, "-m", "mlx_omarchy_serve", "serve", model,
                "--context", str(ctx), "--prefill-step-size", str(prefill),
                "--prompt-cache-size", str(prompt_cache),
                "--host", host, "--port", str(port), "--yes"]
        if weights_gib is not None:
            argv += ["--weights-gib", f"{weights_gib:.2f}"]
        return argv + extra
    # fallback: plain mlx_lm server has no context flag (serves the checkpoint's own window)
    argv = [PY, "-m", "mlx_lm", "server", "--model", model,
            "--host", host, "--port", str(port)]
    return argv + extra


def format_params(model: str, ctx: int, prefill: int, weights_gib: float | None,
                  host: str, port: int, prompt_cache: int = 0) -> str:
    wg = f"{weights_gib:.2f} GiB" if weights_gib is not None else "auto (checkpoint size)"
    argv = build_serve_argv(model, ctx, prefill, weights_gib, host, port, prompt_cache)
    cmd = " ".join(argv)
    return "\n".join([
        f"target          : {model}",
        f"context         : {ctx} ({ctx_label(ctx)})",
        f"prefill step    : {prefill} tokens per chunk",
        f"weights         : {wg}",
        f"prompt cache    : {prompt_cache}",
        f"host:port       : {host}:{port}",
        f"admitted server : {'mlx-omarchy-serve (omarchy-mlx budget)' if omarchy_serve_available() else 'mlx_lm server (fallback)'}",
        f"command         : {cmd}",
    ])


def _menu(title: str, labels: list[str], default: int = 0) -> int | None:
    """fzf -> gum -> numbered menu. Returns the chosen index, or None on cancel."""
    picker = os.environ.get("MLX_PICKER") or "auto"

    def enabled(name: str) -> bool:
        return picker == name or (picker == "auto" and shutil.which(name) is not None)

    if enabled("fzf"):
        p = subprocess.run(["fzf", f"--prompt={title}> ", "--height=45%", "--no-sort"],
                           input="\n".join(labels), text=True, capture_output=True)
        if p.returncode != 0 or not p.stdout.strip():
            return None
        try:
            return labels.index(p.stdout.strip())
        except ValueError:
            return None
    if enabled("gum"):
        p = subprocess.run(["gum", "choose", "--header", title] + labels, text=True, capture_output=True)
        if p.returncode != 0 or not p.stdout.strip() or p.stdout.strip() not in labels:
            return None
        return labels.index(p.stdout.strip())
    print(title)
    for i, lab in enumerate(labels, 1):
        print(f"  {i:2d}) {lab}")
    try:
        raw = input(f"choice [{default + 1}]> ").strip()
    except (EOFError, KeyboardInterrupt):
        return None
    if not raw:
        return default
    if raw.isdigit() and 1 <= int(raw) <= len(labels):
        return int(raw) - 1
    return None


def pick_context(default: int = DEFAULT_CTX) -> int | None:
    """Interactive context menu (fzf -> gum -> numbered): Enter keeps the default (128K)."""
    opts = sorted(set(list(CTX_TIERS) + [(32768, "32K"), (65536, "64K")]), key=lambda x: x[0])
    ordered = [(default, ctx_label(default))] + [(n, lab) for n, lab in opts if n != default]
    labels = [f"{lab:<6} {n:>8} tokens{'  (default)' if n == default else ''}" for n, lab in ordered]
    labels.append("custom value… (type tokens, e.g. 98304 or 96k)")
    sel = _menu("MLX context — Enter keeps the default", labels, 0)
    if sel is None:
        return None
    if sel == len(labels) - 1:
        try:
            raw = input("context (tokens or e.g. 96k/128k/1m)> ").strip()
        except (EOFError, KeyboardInterrupt):
            return None
        if not raw:
            return default
        try:
            return parse_ctx(raw)
        except argparse.ArgumentTypeError as exc:
            print(str(exc), file=sys.stderr)
            return None
    return ordered[sel][0]


def edit_params(ctx: int, prefill: int, weights_gib: float | None, host: str, port: int,
                prompt_cache: int) -> tuple | None:
    """Interactive edit of the whole serve parameter list; Enter keeps each default."""
    def ask(label, default):
        try:
            raw = input(f"{label} [{default}]: ").strip()
        except (EOFError, KeyboardInterrupt):
            return None
        return raw or default

    global_ctx = pick_context(ctx)
    if global_ctx is None:
        return None
    ctx = global_ctx
    prefill_raw = ask("prefill step (tokens per chunk)", prefill)
    wraw = ask("weights (GiB)", f"{weights_gib:.2f}" if weights_gib is not None else "auto")
    pc_raw = ask("prompt cache entries", prompt_cache)
    host_raw = ask("host", host)
    port_raw = ask("port", port)
    if None in (prefill_raw, wraw, pc_raw, host_raw, port_raw):
        return None
    try:
        return (ctx, int(prefill_raw), None if str(wraw) == "auto" else float(wraw),
                str(host_raw), int(port_raw), int(pc_raw))
    except ValueError as exc:
        print(f"bad value: {exc}", file=sys.stderr)
        return None


def interactive_launch(target: str, ctx: int, prefill: int, weights_gib: float | None,
                       host: str, port: int, prompt_cache: int) -> tuple | None:
    """Strata-launch style flow: show the parameter list, Enter accepts the defaults (128K),
    'change context' / 'edit all parameters' adjust them, then launch."""
    while True:
        ctxlab = ctx_label(ctx)
        wglab = f"{weights_gib:.2f} GiB" if weights_gib is not None else "auto"
        labels = [
            f"▶  launch with defaults — context {ctxlab}, prefill {prefill}, weights {wglab}, "
            f"cache {prompt_cache}, {host}:{port}",
            "change context… (32K/64K/128K/256K/512K/1M/custom)",
            "edit all parameters… (context, prefill, weights, prompt cache, host, port)",
            "print the command and quit",
            "cancel",
        ]
        print(format_params(target, ctx, prefill, weights_gib, host, port, prompt_cache), file=sys.stderr)
        sel = _menu("MLX launch — Enter = defaults", labels, 0)
        if sel is None or sel == 4:
            return None
        if sel == 0:
            return (ctx, prefill, weights_gib, host, port, prompt_cache)
        if sel == 1:
            new_ctx = pick_context(ctx)
            if new_ctx is not None:
                ctx = new_ctx
            continue
        if sel == 2:
            edited = edit_params(ctx, prefill, weights_gib, host, port, prompt_cache)
            if edited is not None:
                ctx, prefill, weights_gib, host, port, prompt_cache = edited
            continue
        if sel == 3:
            return None


def presets_path() -> Path:
    """The curated MLX preset list: env override, the installed copy, then the repo tree."""
    cands = [os.environ.get("MLX_SERVER_PRESETS", "")]
    cands += [
        str(Path(os.environ.get("MLX_SERVER_PREFIX", str(Path.home() / ".local/share/mlx-server"))) / "model-presets.json"),
        str(Path(__file__).resolve().with_name("model-presets.json")),
        str(Path(__file__).resolve().parent.parent / "mlx" / "model-presets.json"),
    ]
    for c in cands:
        if c and Path(c).is_file():
            return Path(c)
    return Path(cands[1])


def load_presets() -> list[dict]:
    p = presets_path()
    if not p.is_file():
        return []
    try:
        doc = json.loads(p.read_text())
    except Exception:
        return []
    rows = doc.get("models") if isinstance(doc, dict) else doc
    return [r for r in (rows or []) if isinstance(r, dict) and r.get("id")]


def preset_by_id(pid: str) -> dict | None:
    for r in load_presets():
        if r.get("id") == pid:
            return r
    return None


OMARCHY_HOME = os.environ.get("MLX_OMARCHY_HOME") or os.path.join(
    os.path.expanduser("~"), ".local", "share", "mlx-omarchy"
)

_child_env = dict(os.environ)
_pypaths = [p for p in [PYLIB, OMARCHY_HOME] if p and Path(p).is_dir()]
if _child_env.get("PYTHONPATH"):
    _pypaths.append(_child_env["PYTHONPATH"])
if _pypaths:
    _child_env["PYTHONPATH"] = ":".join(_pypaths)
if ICD and Path(ICD).exists():
    _child_env["VK_ICD_FILENAMES"] = ICD

_cache: dict[str, str] = {}


def _run(code: str) -> tuple[int, str]:
    """(returncode, combined output) from the packaged MLX interpreter."""
    p = subprocess.run([PY, "-c", code], capture_output=True, text=True, env=_child_env)
    return p.returncode, (p.stdout + p.stderr).strip()


def versions() -> tuple[str, str, str]:
    """(mlx, mlx_lm, device) for the interpreter the shim points at."""
    rc, out = _run(
        "import mlx.core as mx, mlx_lm\n"
        "print(f'{mx.__version__}|{mlx_lm.__version__}|{mx.default_device()}')"
    )
    if rc != 0:
        return ("?", "?", out.split("\n")[-1][:60])
    parts = out.split("\n")[-1].split("|")
    return (parts[0], parts[1], parts[2] if len(parts) > 2 else "?")


def engine_model_types() -> list[str]:
    """Every model_type the installed mlx-lm implements, read from its own models/ tree.

    A model type is either a single module (models/<type>.py) or a package directory
    (models/<type>/__init__.py) — both count.
    """
    if "__types__" not in _cache:
        rc, out = _run(
            "import pathlib, mlx_lm.models as m\n"
            "d = pathlib.Path(m.__file__).parent\n"
            "names = sorted(p.name[:-3] for p in d.glob('*.py') if p.name != '__init__.py')\n"
            "names += sorted(p.name for p in d.iterdir() if p.is_dir() and (p / '__init__.py').exists())\n"
            "print(' '.join(sorted(set(names))))"
        )
        _cache["__types__"] = out.split("\n")[-1] if rc == 0 else ""
    return _cache["__types__"].split()


def remapping() -> dict:
    if "__remap__" not in _cache:
        rc, out = _run(
            "import json\n"
            "try:\n from mlx_lm.utils import MODEL_REMAPPING as R\n"
            "except Exception:\n from mlx_lm.models import MODEL_REMAPPING as R\n"
            "print(json.dumps(R))"
        )
        _cache["__remap__"] = out.split("\n")[-1] if rc == 0 else "{}"
    try:
        return json.loads(_cache["__remap__"])
    except Exception:
        return {}


def model_type_supported(model_type: str) -> tuple[str, str]:
    """(resolved package, 'yes'|'no') for a config.json model_type."""
    t = (model_type or "").lower().replace("-", "_")
    if t not in _cache:
        pkg = remapping().get(t, t)
        _cache[t] = pkg
        rc, _out = _run(f"import mlx_lm.models.{pkg}")
        _cache["sup:" + t] = "yes" if rc == 0 else "no"
    return _cache[t], _cache["sup:" + t]


def dir_size(path: Path) -> int:
    total = 0
    for root, _dirs, files in os.walk(path):
        for f in files:
            try:
                total += os.lstat(os.path.join(root, f)).st_size
            except OSError:
                pass
    return total


def inflight(path: Path) -> int:
    n = 0
    for root, _dirs, files in os.walk(path):
        if os.path.basename(root) == "download":
            n += sum(1 for f in files if f.endswith(".incomplete"))
    return n


def shard_state(path: Path) -> tuple[str, str]:
    """(state, note) — READY when every shard the index names is present, whatever markers are left."""
    idx = path / "model.safetensors.index.json"
    missing = []
    if idx.exists():
        try:
            names = set(json.loads(idx.read_text())["weight_map"].values())
            missing = sorted(n for n in names if not (path / n).exists())
        except Exception:
            pass
    live = inflight(path)
    # a `.incomplete` marker left beside a complete shard is stale (crashed run, or an earlier
    # attempt hf abandoned) — it must not dress a finished pack up as still downloading
    if missing:
        return ("DOWNLOADING" if live else "PARTIAL"), f"{len(missing)} shard(s) missing"
    weights = list(path.glob("model*.safetensors")) + list(path.glob("*.gguf"))
    if not weights:
        return ("DOWNLOADING" if live else "ABSENT"), ("in flight" if live else "no weights")
    return "READY", ""


def discover() -> list[dict]:
    rows = []
    if not MODELS.exists():
        return rows
    for cfg in sorted(MODELS.glob("**/config.json")):
        d = cfg.parent
        if "huggingface" in d.parts or ".cache" in d.parts:
            continue
        if len(d.relative_to(MODELS).parts) > 4:
            continue
        try:
            c = json.loads(cfg.read_text())
        except Exception:
            continue
        mt = c.get("model_type") or (c.get("text_config") or {}).get("model_type") or "?"
        pkg, sup = model_type_supported(mt)
        q = c.get("quantization") or c.get("quantization_config") or {}
        bits = q.get("bits")
        window = (c.get("max_position_embeddings") or (c.get("text_config") or {}).get("max_position_embeddings")
                  or c.get("context_length") or (c.get("text_config") or {}).get("context_length"))
        state, note = shard_state(d)
        rows.append(
            dict(path=str(d), name=str(d.relative_to(MODELS)), state=state, note=note, lane="mlx",
                 arch=mt, pkg=pkg, supported=sup, size=dir_size(d), bits=bits, window=window,
                 experts=c.get("num_experts") or (c.get("text_config") or {}).get("num_experts"))
        )
    return rows


def gguf_header(path: Path, limit: int = 8 << 20) -> dict:
    """Read a GGUF's metadata block (enough of it) — architecture, quant label, expert geometry."""
    import struct

    fmt = {0: "<B", 1: "<b", 2: "<H", 3: "<h", 4: "<I", 5: "<i", 6: "<f", 7: "<B", 10: "<Q", 11: "<q", 12: "<d"}
    size = {0: 1, 1: 1, 2: 2, 3: 2, 4: 4, 5: 4, 6: 4, 7: 1, 10: 8, 11: 8, 12: 8}
    out: dict = {}
    with open(path, "rb") as f:
        buf = f.read(limit)
    if buf[:4] != b"GGUF":
        return out
    i = 4

    def take(n: int) -> bytes:
        nonlocal i
        if i + n > len(buf):
            raise EOFError
        b = buf[i:i + n]
        i += n
        return b

    def u32() -> int:
        return struct.unpack("<I", take(4))[0]

    def u64() -> int:
        return struct.unpack("<Q", take(8))[0]

    def string() -> str:
        return take(u64()).decode("utf-8", "replace")

    def value(t: int):
        if t == 8:
            return string()
        if t == 9:
            et, n = u32(), u64()
            if et == 8:
                return [string() for _ in range(n)]
            take(n * size[et])
            return None
        v = struct.unpack(fmt[t], take(size[t]))[0]
        return v

    try:
        version, n_tensors, n_kv = u32(), u64(), u64()
        out["gguf_version"] = version
        out["n_tensors"] = n_tensors
        for _ in range(n_kv):
            k, t = string(), u32()
            v = value(t)
            if k.startswith(("general.", "qwen4exp.", "qwen4.", "qwen3.")):
                out[k] = v
    except (EOFError, KeyError, struct.error):
        pass
    return out


def gguf_packs() -> list[dict]:
    """GGUF builds: the llama.cpp lane. ONE row per build directory, not per file.

    A repo layout links the shared PLE table and the projector into every build folder, so the same
    bytes appear in 20 directories; the row names the largest real weight file in that directory and
    ignores `mmproj*`. A directory holding only dangling links (shared/ not fetched yet) is reported
    PARTIAL instead of raising — a broken symlink used to abort the whole listing.
    """
    rows = []
    if not MODELS.exists():
        return rows
    by_dir: dict[Path, list[Path]] = {}
    for g in sorted(MODELS.glob("**/*.gguf")):
        d = g.parent
        if "huggingface" in d.parts or ".cache" in d.parts:
            continue
        if len(d.relative_to(MODELS).parts) > 4:
            continue
        by_dir.setdefault(d, []).append(g)
    for d, files in sorted(by_dir.items()):
        real, dangling = [], []
        for g in files:
            if g.name.startswith("mmproj"):
                continue
            try:
                if not g.exists():          # follows the link: False when shared/ is missing
                    dangling.append(g.name)
                    continue
                real.append((g.stat().st_size, g))
            except OSError:
                dangling.append(g.name)
        if not real:
            rows.append(dict(path=str(d), name=str(d.relative_to(MODELS)), file=None, state="PARTIAL",
                             note=f"{len(dangling)} dangling link(s)", arch="?", pkg="gguf", supported="n/a",
                             lane="gguf", size=0, bits=None, experts=None, ctx=None))
            continue
        size, g = max(real)
        try:
            h = gguf_header(g)
        except Exception:
            h = {}
        state, note = "READY", h.get("general.size_label") or ""
        live = inflight(d)
        if live:
            state, note = "DOWNLOADING", f"{live} in flight"
        elif size < 1 << 30 and dangling:
            state, note = "PARTIAL", "weights + dangling links"
        rows.append(dict(path=str(d), name=str(d.relative_to(MODELS)), file=g.name, state=state, note=note,
                         arch=h.get("general.architecture") or "?", pkg="gguf", supported="n/a",
                         lane="gguf", size=size, bits=None, experts=h.get("qwen4exp.expert_count"),
                         ctx=h.get("qwen4exp.context_length") or h.get("qwen3.context_length")))
    return rows


def fmt(n: int) -> str:
    return f"{n / 1e9:6.1f} GB"


def cmd_list(as_json: bool = False) -> int:
    rows = [r for r in discover()] + gguf_packs()
    rows.sort(key=lambda r: r["name"])
    if as_json:
        print(json.dumps(rows, indent=1))
        return 0
    if not rows:
        print(f"nothing under {MODELS} (a model directory is one that holds config.json)")
        return 1
    mlx_v, lml_v, dev = versions()
    print(f"{MODELS}  |  mlx {mlx_v}  mlx-lm {lml_v}  {dev}   [{'qwen4_exp ok' if model_type_supported('qwen4_exp')[1] == 'yes' else 'qwen4_exp MISSING'}]")
    w = max(len(r["name"]) for r in rows)
    print(f"{'STATE':<12} {'LANE':<5} {'NAME':<{w}}  {'ARCH':<12} {'MLX-LM':<6} {'QUANT':<6} {'SIZE':>10} {'128k/256k':<9}  NOTE")
    for r in rows:
        quant = f"{r['bits']}b" if r["bits"] else "-"
        win = r.get("window") or r.get("ctx") or 0
        # what the pack itself declares: both tiers are inside qwen4exp's 1M window, the binding
        # constraint is memory, not the model
        tiers = "/".join(t for t, n in (("128k", 131072), ("256k", 262144)) if win and win >= n) or "-"
        print(f"{r['state']:<12} {r['lane']:<5} {r['name']:<{w}}  {r['arch']:<12} {r['supported']:<6} {quant:<6} {fmt(r['size']):>10} {tiers:<9}  {r['note']}")
    mlx = [r for r in rows if r["lane"] == "mlx"]
    ok = sum(1 for r in mlx if r["supported"] == "yes")
    print(f"\n{ok}/{len(mlx)} MLX packs have a model implementation in this mlx-lm build"
          f"; {len(rows) - len(mlx)} GGUF build(s) are the llama.cpp lane (mlx_lm.server cannot load them)")
    if ok < len(mlx):
        print("a pack with MLX-LM=no cannot be served here: the engine has no module for its model_type")
    return 0


def cmd_support(pattern: str = "") -> int:
    types = engine_model_types()
    if pattern:
        types = [t for t in types if pattern.lower() in t.lower()]
    mlx_v, lml_v, _ = versions()
    print(f"mlx-lm {lml_v} (mlx {mlx_v}) implements {len(types)} model types"
          f"{f' matching {pattern!r}' if pattern else ''}:")
    for i in range(0, len(types), 6):
        print("  " + "  ".join(f"{t:<18}" for t in types[i:i + 6]).rstrip())
    rm = remapping()
    if rm and not pattern:
        print("\nremapped (config model_type -> implementation):")
        for k, v in sorted(rm.items()):
            print(f"  {k:<22} -> {v}")
    print("\nread from the installed tree, not a README: mlx_lm/models/*/ packages plus MODEL_REMAPPING")
    return 0


def cmd_check() -> int:
    mlx_v, lml_v, dev = versions()
    print(f"interpreter : {PY}")
    print(f"engine      : omarchy-mlx venv {os.path.dirname(os.path.dirname(PY))}")
    print(f"mlx {mlx_v} | mlx-lm {lml_v} | device {dev}")
    print(f"icd         : {ICD or '(auto — system Vulkan ICD, omarchy-mlx picks it)'}")
    print(f"presets     : {presets_path()}")
    rc, probe = _run(
        "import mlx.core as mx\n"
        "a=mx.random.normal((256,256),dtype=mx.float16); mx.eval(a@a)\n"
        "print('gpu compute ok')"
    )
    print(f"gpu         : {'gpu compute ok' if rc == 0 else probe.splitlines()[-1] if probe else 'FAILED'}")
    bad = 0
    for t in [t for t in (os.environ.get("MLX_REQUIRED_TYPES") or "qwen4_moe,qwen4_exp").split(",") if t]:
        pkg, sup = model_type_supported(t)
        print(f"required    : {t} -> {pkg} {'ok' if sup == 'yes' else 'MISSING'}")
        bad += sup != "yes"
    for t in ("qwen3_5", "qwen3_5_moe", "qwen3", "gemma4", "glm4_moe", "inkling2_loop"):
        pkg, sup = model_type_supported(t)
        print(f"recent      : {t} -> {pkg} {'ok' if sup == 'yes' else 'MISSING'}")
    return 1 if bad else 0


def preset_dir(row: dict) -> Path:
    return MLX_MODELS / row["id"]


def cmd_presets(pattern: str = "", as_json: bool = False) -> int:
    rows = load_presets()
    if pattern:
        pat = pattern.lower()
        rows = [r for r in rows if pat in r["id"].lower() or pat in str(r.get("family", "")).lower()]
    if not rows:
        print(f"no MLX presets at {presets_path()} (run apply.sh or setup-mlx-server.sh)")
        return 1
    if as_json:
        out = []
        for r in rows:
            d = preset_dir(r)
            st, note = shard_state(d) if d.exists() else ("ABSENT", "")
            out.append({**r, "path": str(d), "state": st, "note": note})
        print(json.dumps(out, indent=1))
        return 0
    mlx_v, lml_v, dev = versions()
    print(f"MLX presets — {presets_path()}  |  mlx {mlx_v}  mlx-lm {lml_v}  {dev}")
    print(f"{'STATE':<12} {'ID':<30} {'FAMILY':<8} {'MODEL_TYPE':<22} {'ENGINE':<10} {'QUANT':<16} {'SIZE':>8} {'CTX':>9}  NOTE")
    ready = 0
    for r in rows:
        d = preset_dir(r)
        st, note = shard_state(d) if d.exists() else ("ABSENT", "not fetched")
        if st == "READY":
            ready += 1
        mt = str(r.get("model_type") or "?")
        eng = str(r.get("engine") or "mlx-lm")
        if eng == "mlx-lm":
            _pkg, sup = model_type_supported(mt)
            eng_disp = "mlx-lm" if sup == "yes" else "MISSING"
        else:
            eng_disp = eng.split(":", 1)[0]
        ctx = r.get("context") or 0
        size_on = dir_size(d) if d.exists() else 0
        print(f"{st:<12} {r['id']:<30} {str(r.get('family','-')):<8} {mt:<22} {eng_disp:<10} "
              f"{str(r.get('quant','-')):<16} {r.get('size_gb',0):>6.1f}GB {ctx:>9}  {note or r.get('notes','')}")
    print(f"\n{len(rows)} preset(s); {ready} READY under {MLX_MODELS} — fetch with: fetch-mlx.sh --only <group|id>")
    return 0


def pick(rows: list[dict]) -> str | None:
    ready = [r for r in rows if r["state"] == "READY" and r["supported"] == "yes"]
    if not ready:
        print("nothing runnable under %s (READY + a model implementation for its arch)" % MODELS, file=sys.stderr)
        return None
    menu = [f"{r['name']}  [{r['arch']}, {fmt(r['size']).strip()}]" for r in ready]
    if shutil.which("fzf"):
        p = subprocess.run(["fzf", "--prompt=mlx model> ", "--height=40%"], input="\n".join(menu),
                           text=True, capture_output=True)
        if p.returncode == 0 and p.stdout.strip():
            return ready[menu.index(p.stdout.strip())]["path"]
        return None
    if shutil.which("gum"):
        p = subprocess.run(["gum", "choose"] + menu, text=True, capture_output=True)
        if p.returncode == 0 and p.stdout.strip():
            return ready[menu.index(p.stdout.strip())]["path"]
        return None
    for i, m in enumerate(menu, 1):
        print(f"  {i:2d}) {m}")
    try:
        n = int(input("serve which> ").strip())
    except (ValueError, EOFError):
        return None
    return ready[n - 1]["path"] if 1 <= n <= len(ready) else None


def mem_available() -> int | None:
    """Bytes of memory the machine can still hand out (None when it cannot be read)."""
    if Path("/proc/meminfo").exists():
        for line in Path("/proc/meminfo").read_text().splitlines():
            if line.startswith("MemAvailable:"):
                return int(line.split()[1]) * 1024
        return None
    try:  # macOS: total RAM; the wired limit, not free pages, is what bites there
        return int(subprocess.run(["sysctl", "-n", "hw.memsize"], capture_output=True, text=True).stdout)
    except Exception:
        return None


def fit_warning(path: Path) -> str:
    """The pack's size against what is actually free — READY does not mean it fits."""
    size = dir_size(path)
    avail = mem_available()
    if not avail:
        return ""
    if size <= 0.75 * avail:
        return ""
    if sys.platform == "darwin":
        return (f"warning: {size / 1e9:.1f} GB of weights against {avail / 1e9:.0f} GB of RAM — raise the GPU "
                f"wired limit first: sudo sysctl iogpu.wired_limit_mb={int(size / 1e6) + 2048}")
    return (f"warning: {size / 1e9:.1f} GB of weights against {avail / 1e9:.1f} GB free — the load may fail with "
            f"VK_ERROR_OUT_OF_DEVICE_MEMORY (stop other GPU work, or use a smaller quant)")


def main() -> int:
    ap = argparse.ArgumentParser(add_help=False, description="list/check/serve MLX models")
    ap.add_argument("model", nargs="?", help="model directory, preset id or HF repo id; omit to pick")
    ap.add_argument("--list", action="store_true", help="table of every model under MODELS_DIR")
    ap.add_argument("--json", action="store_true", help="with --list / --presets: machine-readable")
    ap.add_argument("--support", nargs="?", const="", metavar="PATTERN", help="model types this mlx-lm implements")
    ap.add_argument("--presets", nargs="?", const="", metavar="PATTERN",
                    help="the curated MLX presets (mlx/model-presets.json) and which are READY on disk")
    ap.add_argument("--check", action="store_true", help="engine, GPU and required model types")
    ap.add_argument("--host", default=os.environ.get("MLX_SERVER_HOST", "127.0.0.1"))
    ap.add_argument("--port", type=int, default=DEFAULT_PORT)
    ap.add_argument("--ctx", "--context", dest="ctx", default=None, metavar="TOKENS",
                    help="admitted context window (default 128K; 128k|256k|512k|1m or tokens; "
                         "env MLX_CONTEXT). Interactive menu when serving from a terminal without --ctx")
    ap.add_argument("--prefill-step-size", type=int, default=DEFAULT_PREFILL_STEP,
                    help=f"tokens per prefill chunk (default {DEFAULT_PREFILL_STEP}; env MLX_PREFILL_STEP_SIZE)")
    ap.add_argument("--prompt-cache-size", type=int, default=int(os.environ.get("MLX_PROMPT_CACHE_SIZE") or 0),
                    help="mlx-lm prompt cache entries (default 0)")
    ap.add_argument("--weights-gib", type=float, default=None,
                    help="checkpoint size in GiB for the budget (default: preset size or the pack's safetensors)")
    ap.add_argument("--params", action="store_true",
                    help="print the default serve parameter list (128K context) and exit")
    ap.add_argument("--edit", action="store_true", help="edit the serve parameters interactively before launch")
    ap.add_argument("--no-prompt", action="store_true", help="do not open the context menu; use --ctx/MLX_CONTEXT/none")
    ap.add_argument("-h", "--help", action="store_true")
    args, passthrough = ap.parse_known_args()

    def params_report(target: str | None, row: dict | None) -> str:
        ctx = parse_ctx(args.ctx) if args.ctx else DEFAULT_CTX
        wg = weights_gib_for(target if target and Path(target).exists() else None, row, args.weights_gib)
        return format_params(target or "<preset|HF repo|model dir>", ctx, args.prefill_step_size,
                             wg, args.host, args.port, args.prompt_cache_size)

    if args.help:
        print(__doc__)
        print("serve parameters (defaults, 128K):")
        print("  --ctx 128k           context window; 128k | 256k | 512k | 1m or tokens (interactive menu by default)")
        print("  --prefill-step-size 128   tokens per prefill chunk")
        print("  --weights-gib       checkpoint size for the omarchy-mlx budget (auto from preset/pack)")
        print("  --prompt-cache-size 0   mlx-lm prompt cache entries")
        print("  --host 127.0.0.1 --port 8090")
        print("  --params            print this parameter list + the exact command and exit")
        print("  --edit              edit context/prefill/weights/prompt-cache/host/port interactively before launch")
        print("  --no-prompt         skip the interactive launch screen (scripts get the defaults)")
        print("  interactive screen  Enter serves the defaults; change context; edit all parameters (MLX_PICKER=fzf|gum|plain)")
        return 0
    if args.list:
        return cmd_list(args.json)
    if args.support is not None:
        return cmd_support(args.support)
    if args.presets is not None:
        return cmd_presets(args.presets, args.json)
    if args.check:
        return cmd_check()

    if args.params:
        target = args.model
        row = None
        if target:
            row = preset_by_id(target)
            if row is not None:
                eng = str(row.get("engine") or "mlx-lm")
                if eng != "mlx-lm":
                    print(f"preset {target} uses omarchy-mlx's {eng} backend — serve it with:\n"
                          f"  mlx-omarchy-serve serve {preset_dir(row)}   (or the catalog id)", file=sys.stderr)
                    return 2
                target = str(preset_dir(row))
            else:
                row = preset_for_model(target)
        try:
            print(params_report(target, row))
        except argparse.ArgumentTypeError as exc:
            print(f"error: {exc}", file=sys.stderr)
            return 2
        return 0

    model = args.model
    preset_row = None
    if model and not Path(model).exists() and "/" not in model:
        preset_row = preset_by_id(model)
        if preset_row is not None:
            eng = str(preset_row.get("engine") or "mlx-lm")
            if eng != "mlx-lm":
                print(f"preset {model} uses omarchy-mlx's {eng} backend — serve it with:\n"
                      f"  mlx-omarchy-serve serve {preset_dir(preset_row)}   (or the catalog id)", file=sys.stderr)
                return 2
            model = str(preset_dir(preset_row))
    if not model:
        model = pick(discover())
        if not model:
            return 2
    if not preset_row and model:
        preset_row = preset_for_model(model)

    if not Path(model).exists() and Path(model).is_absolute():
        print(f"no such model directory: {model}", file=sys.stderr)
        return 2
    ctx = DEFAULT_CTX
    try:
        if args.ctx:
            ctx = parse_ctx(args.ctx)
    except argparse.ArgumentTypeError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    if Path(model).exists():
        if list(Path(model).glob("*.gguf")):
            print(f"refusing to serve: {model} holds GGUF weights — that is the llama.cpp lane:\n"
                  f"  llama-server -m {sorted(Path(model).glob('*.gguf'))[0]} --jinja -c 32768 --port {args.port}",
                  file=sys.stderr)
            return 2
        st, note = shard_state(Path(model))
        if st != "READY":
            print(f"refusing to serve: {model} is {st.lower()} ({note}) — finish the fetch first",
                  file=sys.stderr)
            return 2
        mt = "?"
        win = 0
        try:
            c = json.loads((Path(model) / "config.json").read_text())
            mt = c.get("model_type", "?")
            win = (c.get("max_position_embeddings")
                   or (c.get("text_config") or {}).get("max_position_embeddings") or 0)
        except Exception:
            pass
        pkg, sup = model_type_supported(mt)
        if sup != "yes":
            print(f"refusing to serve: model_type {mt} -> mlx_lm.models.{pkg} is not in this build\n"
                  f"  fix: setup-mlx-server.sh --force", file=sys.stderr)
            return 2

    # interactive launch (terminal only; scripts get the defaults: 128K context, prefill 128, ...)
    if sys.stdin.isatty() and not args.no_prompt:
        wg0 = weights_gib_for(Path(model) if Path(model).exists() else None, preset_row, args.weights_gib)
        if args.edit:
            edited = edit_params(ctx, args.prefill_step_size, wg0, args.host, args.port,
                                 args.prompt_cache_size)
        elif args.ctx is None:
            edited = interactive_launch(model, ctx, args.prefill_step_size, wg0, args.host,
                                        args.port, args.prompt_cache_size)
        else:
            edited = (ctx, args.prefill_step_size, wg0, args.host, args.port, args.prompt_cache_size)
        if edited is None:
            print("cancelled", file=sys.stderr)
            return 1
        ctx, args.prefill_step_size, args.weights_gib, args.host, args.port, args.prompt_cache_size = edited

    if Path(model).exists() and win and ctx > win:
        print(f"refusing to serve: --ctx {ctx} exceeds this pack's window ({win})", file=sys.stderr)
        return 2
    wg = weights_gib_for(Path(model) if Path(model).exists() else None, preset_row, args.weights_gib)
    print(format_params(model, ctx, args.prefill_step_size, wg, args.host, args.port,
                        args.prompt_cache_size), file=sys.stderr)
    kv = ctx * 20480 / 2**30  # qwen4-style MoE estimate; omarchy-mlx budget computes the real figure
    print(f"note: rough KV for {ctx_label(ctx)} ≈ {kv:.2f} GiB on top of the weights", file=sys.stderr)

    argv = build_serve_argv(model, ctx, args.prefill_step_size, wg, args.host, args.port,
                            args.prompt_cache_size, passthrough)
    print(f"serving {model} on http://{args.host}:{args.port}/v1  (ctrl-c to stop)", file=sys.stderr)
    if Path(model).exists():
        warn = fit_warning(Path(model))
        if warn:
            print(warn, file=sys.stderr)
    os.execvpe(argv[0], argv, _child_env)


if __name__ == "__main__":
    sys.exit(main())
