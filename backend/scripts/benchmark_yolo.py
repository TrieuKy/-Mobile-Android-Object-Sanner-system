r"""Benchmark YOLO11n inference latency (p50/p95) and Grade 6 vocabulary mapping.

Run from backend/:
    .\.venv\Scripts\python.exe scripts/benchmark_yolo.py
"""
from __future__ import annotations

import math
import statistics
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.ai.detector import YoloDetector  # noqa: E402
from app.database.base import Base  # noqa: E402
from app.database.seed_grade6 import seed_database  # noqa: E402
from app.database.session import SessionLocal, engine  # noqa: E402
from app.services.curriculum import resolve_labels_to_vocabulary  # noqa: E402


def percentile(values: list[float], pct: float) -> float:
    ordered = sorted(values)
    idx = min(len(ordered) - 1, math.ceil((pct / 100.0) * len(ordered)) - 1)
    return ordered[max(0, idx)]


def main() -> None:
    Base.metadata.create_all(bind=engine)
    db = SessionLocal()
    try:
        seed_database(db)
        detector = YoloDetector()
        image_paths = sorted(Path("../assets/images").glob("*.jpg"))
        if not image_paths:
            print("No sample images found in ../assets/images")
            return

        # Warmup
        detector.detect(image_paths[0].read_bytes())

        latencies: list[float] = []
        print("=== English Vision 6 — YOLO11n Benchmark ===")
        for path in image_paths:
            raw = path.read_bytes()
            per_img: list[float] = []
            last_out = None
            for _ in range(10):
                last_out = detector.detect(raw, confidence_threshold=0.45)
                per_img.append(last_out.latency_ms)
                latencies.append(last_out.latency_ms)

            labels = [d.label for d in last_out.detections]
            resolved = resolve_labels_to_vocabulary(db, detector.model_id, labels)
            mapped_summary = [
                f"{d.label}({d.confidence:.2f}) -> "
                + (
                    resolved[d.label].vocabulary.word
                    if d.label in resolved and resolved[d.label].vocabulary
                    else "unmapped"
                )
                for d in last_out.detections
            ]
            print(
                f"- {path.name}: p50={statistics.median(per_img):.2f}ms, "
                f"p95={percentile(per_img, 95):.2f}ms | {mapped_summary}"
            )

        print(
            f"OVERALL ({len(latencies)} runs): "
            f"p50={statistics.median(latencies):.2f}ms, "
            f"p95={percentile(latencies, 95):.2f}ms, "
            f"max={max(latencies):.2f}ms (NFR01 target <= 3000ms)"
        )
    finally:
        db.close()


if __name__ == "__main__":
    main()
