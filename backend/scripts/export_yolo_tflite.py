"""Export Ultralytics YOLO11n weights to TFLite for SCAN-08 On-Device Offline mode.

Usage (requires Python 3.11/3.12 with tensorflow + onnx2tf installed):
    python scripts/export_yolo_tflite.py --weights ../ai_models/yolo11n.pt --out ../assets/models/yolo11n_float16.tflite
"""
from __future__ import annotations

import argparse
import hashlib
import json
import shutil
from pathlib import Path


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description="Export YOLO11n to TFLite for Flutter Android")
    parser.add_argument("--weights", default="../ai_models/yolo11n.pt")
    parser.add_argument("--out", default="../assets/models/yolo11n_float16.tflite")
    parser.add_argument("--imgsz", type=int, default=640)
    args = parser.parse_args()

    from ultralytics import YOLO

    weights = Path(args.weights)
    model = YOLO(str(weights))
    exported = Path(model.export(format="tflite", imgsz=args.imgsz, half=False))

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(exported, out_path)

    file_hash = sha256_file(out_path)
    print(f"Exported TFLite model to: {out_path} ({out_path.stat().st_size / 1024 / 1024:.2f} MB)")
    print(f"SHA256: {file_hash}")

    manifest_path = Path("../ai_models/manifest.json")
    if manifest_path.exists():
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        for entry in manifest.get("models", []):
            if entry.get("model_id") == "yolo11n-tflite-offline":
                entry["file_hash"] = file_hash
        manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
        print("Updated ai_models/manifest.json hash.")


if __name__ == "__main__":
    main()
