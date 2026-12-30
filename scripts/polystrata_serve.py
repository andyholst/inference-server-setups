#!/usr/bin/env python3
"""List PolyStrata's model catalog and prepare or start a selected model."""

import argparse
import importlib
import json
import os
import re
import shlex
import subprocess
import sys
from pathlib import Path


def fail(message, code=2):
    print(f"polystrata-serve: {message}", file=sys.stderr)
    raise SystemExit(code)


def arg_value(args, *flags):
    for flag in flags:
        if flag in args:
            index = args.index(flag) + 1
            if index < len(args):
                return args[index]
    return None


def normalize(value):
    return re.sub(r"[^a-z0-9]", "", str(value).lower())


def infer_family(name):
    name = name.lower()
    for family in ("nemochonk", "qwen4", "swift", "glimmer", "inkling", "hy4", "ornith", "deepseek41"):
        if family in name:
            return family
    return "unknown"


def read_config(path):
    try:
        value = json.loads(path.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError):
        return None
    return value if isinstance(value, dict) else None


def local_rows():
    roots = [
        ("polystrata", Path(os.environ["POLYSTRATA_INSTALL_DIR"]) / "terminal"),
        ("strata", Path(os.environ["STRATA_INSTALL_DIR"])),
    ]
    rows = []
    for source, root in roots:
        if not root.is_dir():
            continue
        for path in sorted(root.glob("strata-*.json")):
            cfg = read_config(path)
            if not cfg:
                continue
            engine_args = [str(value) for value in cfg.get("args", [])]
            model_path = arg_value(engine_args, "--model", "--native")
            context = arg_value(engine_args, "--ctx", "--max-context")
            model_id = str(cfg.get("model_name") or path.stem.removeprefix("strata-"))
            family = str(cfg.get("family") or infer_family(model_path or model_id))
            model_file = Path(model_path) if model_path else None
            if model_file and not model_file.is_absolute():
                model_file = Path(cfg.get("cwd", root)) / model_file
            if source == "polystrata":
                exe_value = str(cfg.get("exe", ""))
                exe = Path(exe_value) if exe_value else None
                if exe and not exe.is_absolute():
                    exe = Path(cfg.get("cwd", root)) / exe
                status = "registered" if exe and exe.exists() and model_file and model_file.exists() else "incomplete"
            else:
                status = "strata-only"
            rows.append({
                "source": source,
                "family": family,
                "model": model_id,
                "file": str(model_file) if model_file else None,
                "context": int(context) if context and context.isdigit() else None,
                "config_path": str(path),
                "config": cfg,
                "status": status,
            })
    return rows


def upstream_rows():
    source = os.environ.get("POLYSTRATA_SOURCE_DIR")
    if not source:
        return [], "set POLYSTRATA_SOURCE_DIR to a simplexai-labs/PolyStrata checkout"
    terminal = Path(source).expanduser() / "terminal"
    if not (terminal / "setup.py").is_file():
        return [], f"no {terminal}/setup.py"
    sys.path.insert(0, str(terminal))
    try:
        setup = importlib.import_module("setup")
    except Exception as error:
        return [], f"cannot read PolyStrata setup catalog: {error}"
    qwen4_table = getattr(setup, "QWEN4_FAMILIES", {})
    own_path = getattr(setup, "OWN_PATH_FAMILIES", {})
    tables = [
        getattr(setup, "FAMILIES", {}),
        getattr(setup, "PREVIEW_FAMILIES", {}),
        own_path,
        getattr(setup, "HY4_FAMILIES", {}),
        qwen4_table,
        getattr(setup, "POLY_NVFP4_FAMILIES", {}),
    ]
    rows = []
    seen = set()
    for table in tables:
        for family, family_data in table.items():
            if family in seen:
                continue
            seen.add(family)
            try:
                if family in setup.FAMILIES or family in qwen4_table:
                    models = setup.family_models(family)
                else:
                    models = family_data.get("models", {})
            except Exception:
                models = family_data.get("models", {})
            if not models:
                continue
            if family in own_path:
                contexts = family_data.get("contexts") or [c for c in setup.CONTEXTS if c <= 262144]
            elif family_data.get("hy4"):
                contexts = family_data.get("contexts") or setup.CONTEXTS
            else:
                contexts = family_data.get("contexts") or getattr(setup, "POLY_CONTEXTS", setup.CONTEXTS)
            if family_data.get("default_context") is not None:
                default_context = family_data["default_context"]
            elif family in own_path or family_data.get("hy4"):
                default_context = 131072
            else:
                default_context = 32768
            recommended = family_data.get("rec") or list(models)[:1]
            for model in models:
                rows.append({
                    "family": family,
                    "title": family_data.get("title", family),
                    "model": model,
                    "model_id": f"{family_data.get('name', family)}-{model.lower()}",
                    "context": int(default_context),
                    "contexts": contexts,
                    "recommended_models": recommended,
                    "presets": {
                        "context": int(default_context),
                        "context_options": contexts,
                        "vision": bool(family_data.get("vision")),
                        "engine": family_data.get("engine", "poly" if family in setup.FAMILIES or family in qwen4_table else "strata"),
                        "arch": family_data.get("arch"),
                        "port": 8080,
                    },
                })
    return rows, None


def matching_ggufs(model, root):
    root = Path(root).expanduser()
    if not root.is_dir():
        return []
    needle = normalize(model)
    matches = []
    for path in root.rglob("*.gguf"):
        name = path.name.lower()
        if any(word in name for word in ("mmproj", "dflash", "dspark", "mtp-")):
            continue
        if needle and needle in normalize(path.name):
            matches.append(path)
    return sorted(set(matches))


def print_json(value):
    print(json.dumps(value, indent=2, sort_keys=True, default=str))


def print_rows(rows):
    for row in rows:
        context = row.get("context") or "?"
        print(f"{row.get('family', '?'):<18} {row.get('model', '?'):<38} {context!s:>7}  {row.get('source', 'catalog')}")


def main():
    sys.dont_write_bytecode = True
    parser = argparse.ArgumentParser(prog="polystrata-serve", description=__doc__)
    parser.add_argument("--list", "--list-models", dest="list_models", action="store_true",
                        help="list PolyStrata's supported family/model catalog")
    parser.add_argument("--installed", action="store_true", help="list PolyStrata and Strata run configs already on disk")
    parser.add_argument("--family", help="select a family first")
    parser.add_argument("--model", help="select a model/size in that family")
    parser.add_argument("--context", type=int, help="context tokens (default: PolyStrata's family default)")
    parser.add_argument("--port", type=int, default=8080)
    parser.add_argument("--custom-gguf", help="existing GGUF file or folder of shards to reuse")
    parser.add_argument("--json", action="store_true", help="emit JSON")
    parser.add_argument("--dry-run", action="store_true", help="print commands; run neither setup nor server")
    parser.add_argument("--install", action="store_true", help="install only (--no-start); never start a server")
    parser.add_argument("--serve", action="store_true", help="install if needed and start PolyStrata")
    parser.add_argument("--allow-download", action="store_true", help="allow setup to fetch a model when no local GGUF matches")
    args = parser.parse_args()
    if not 1 <= args.port <= 65535:
        fail("--port must be between 1 and 65535")
    if args.install and args.serve:
        fail("choose only one of --install and --serve")

    if args.list_models or args.installed:
        if args.list_models:
            rows, error = upstream_rows()
            if error:
                fail(error)
        else:
            rows = local_rows()
        if args.json:
            print_json(rows)
        else:
            print_rows(rows)
        return 0

    if not args.family and not args.model:
        parser.print_help()
        return 2

    rows, catalog_error = upstream_rows()
    local = local_rows()
    if not rows:
        rows = [row for row in local if row["source"] == "polystrata"]
        if not rows:
            fail(catalog_error or "no PolyStrata catalog is available")

    if args.model and not args.family:
        matches = [row for row in rows if normalize(row["model"]) == normalize(args.model)]
        if len(matches) != 1:
            fail("use --family with --model when a size belongs to more than one family")
        args.family = matches[0]["family"]
    if args.family not in {row["family"] for row in rows}:
        fail(f"unknown family {args.family!r}; use --list-models to see families")

    family_rows = [row for row in rows if row["family"] == args.family]
    if not args.model:
        result = {
            "family": args.family,
            "models": [{key: row.get(key) for key in ("model", "context", "contexts", "recommended_models")} for row in family_rows],
        }
        if args.json:
            print_json(result)
        else:
            print_rows(family_rows)
        return 0

    matches = [row for row in family_rows if normalize(row["model"]) == normalize(args.model)]
    if not matches:
        fail(f"{args.model!r} is not a model of family {args.family!r}; use --list-models")
    if len(matches) > 1:
        fail(f"{args.model} is ambiguous in {args.family}; use --list-models")
    selected = dict(matches[0])
    context = args.context if args.context is not None else int(selected.get("context") or 32768)
    if context < 1:
        fail("--context must be positive")
    selected["context"] = context
    selected.setdefault("contexts", [context])
    selected["presets"] = dict(selected.get("presets", {}), context=context)

    candidates = matching_ggufs(args.model, os.environ["MODELS_DIR"])
    custom_gguf = None
    if args.custom_gguf:
        custom = Path(args.custom_gguf).expanduser()
        if not custom.exists():
            fail(f"--custom-gguf does not exist: {custom}")
        custom_gguf = custom
    elif len(candidates) == 1:
        custom_gguf = candidates[0]
    local_poly = [row for row in local if row["source"] == "polystrata" and
                  (normalize(row["model"]) == normalize(selected["model"]) or
                   row["model"].lower() == selected.get("model_id", selected["model"]).lower())]
    local_poly = local_poly[0] if local_poly else None

    source = Path(os.environ["POLYSTRATA_SOURCE_DIR"]).expanduser() if os.environ.get("POLYSTRATA_SOURCE_DIR") else None
    setup = (Path(os.environ["POLYSTRATA_SETUP"]).expanduser() if os.environ.get("POLYSTRATA_SETUP")
             else (source / "setup.sh" if source else None))
    setup_args = ["--family", args.family, "--model", args.model, "--context", str(context),
                  "--port", str(args.port), "--yes"]
    if custom_gguf:
        setup_args += ["--custom-gguf", str(custom_gguf)]
    setup_command = [str(setup), *setup_args] if setup else None
    registered = bool(local_poly and local_poly["status"] == "registered")
    poly_command = ([os.environ["POLYSTRATA"], "--model", local_poly["model"], "--port", str(args.port)]
                    if local_poly and local_poly["status"] == "registered" else setup_command)

    result = {
        "family": args.family,
        "model": args.model,
        "context": context,
        "contexts": selected["contexts"],
        "presets": selected["presets"],
        "local_ggufs": [str(path) for path in candidates],
        "custom_gguf": str(custom_gguf) if custom_gguf else None,
        "installed_polystrata": local_poly,
        "commands": {
            "install": shlex.join(setup_command + ["--no-start"]) if setup_command else None,
            "serve": shlex.join(poly_command or setup_command) if (poly_command or setup_command) else None,
        },
        "download_needed": custom_gguf is None,
    }
    if args.json or args.dry_run or not (args.install or args.serve):
        print_json(result)
        return 0

    if len(candidates) > 1 and not args.custom_gguf and not (local_poly and local_poly["status"] == "registered"):
        fail("multiple GGUFs match; pass --custom-gguf <file-or-folder>")
    if args.install:
        if not setup or not setup.is_file():
            fail("no PolyStrata setup.sh; set POLYSTRATA_SOURCE_DIR or POLYSTRATA_SETUP")
        if custom_gguf is None and not args.allow_download:
            fail("no unique matching local GGUF; pass --custom-gguf or --allow-download")
        command = setup_command + ["--no-start"]
    else:
        command = poly_command or setup_command
        if command is None:
            fail("no PolyStrata setup or registered model; set POLYSTRATA_SOURCE_DIR")
        if not (local_poly and local_poly["status"] == "registered") and custom_gguf is None and not args.allow_download:
            fail("no matching local GGUF; pass --custom-gguf or --allow-download")
    return subprocess.run(command).returncode


if __name__ == "__main__":
    raise SystemExit(main())
