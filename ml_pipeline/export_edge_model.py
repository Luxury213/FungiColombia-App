"""Export trained PyTorch / timm / YOLOv8s-Cls checkpoints to ONNX for offline mobile inference.

Generates:
1. `<model_name>.onnx` (opset 17, verified with onnxruntime on dummy tensor)
2. `<model_name>_config.json` (input size, normalization, crop_mode, ordered class labels, Open-Set threshold)
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
import onnxruntime as ort
import torch
import torch.nn as nn


def export_timm_or_torch(
    arch: str,
    checkpoint_path: Path,
    id_to_sci: dict[str, str],
    img_size: int,
    output_onnx: Path,
) -> list[str]:
    """Load a timm/torchvision checkpoint and export it to ONNX with exact class order."""
    import timm

    raw_ckpt = torch.load(checkpoint_path, map_location="cpu", weights_only=False)
    ckpt_classes: list[str] | None = None
    if isinstance(raw_ckpt, dict) and "classes" in raw_ckpt:
        ckpt_classes = [str(c) for c in raw_ckpt["classes"]]

    if isinstance(raw_ckpt, dict) and "state_dict" in raw_ckpt:
        state = raw_ckpt["state_dict"]
    elif isinstance(raw_ckpt, dict) and "model_state_dict" in raw_ckpt:
        state = raw_ckpt["model_state_dict"]
    else:
        state = raw_ckpt

    # ImageFolder trains on alphabetically sorted class folder names (species_id)
    ordered_ids = ckpt_classes if ckpt_classes else sorted(id_to_sci.keys())
    labels = [id_to_sci.get(cid, cid) for cid in ordered_ids]

    model = timm.create_model(arch, pretrained=False, num_classes=len(labels))
    cleaned_state = {k.replace("module.", "", 1): v for k, v in state.items()}
    model.load_state_dict(cleaned_state, strict=True)
    model.eval()

    class SoftmaxWrapper(nn.Module):
        def __init__(self, backbone: nn.Module) -> None:
            super().__init__()
            self.backbone = backbone

        def forward(self, x: torch.Tensor) -> torch.Tensor:
            return torch.softmax(self.backbone(x), dim=-1)

    wrapped = SoftmaxWrapper(model).eval()
    dummy = torch.randn(1, 3, img_size, img_size)
    output_onnx.parent.mkdir(parents=True, exist_ok=True)

    torch.onnx.export(
        wrapped,
        dummy,
        str(output_onnx),
        input_names=["image"],
        output_names=["probabilities"],
        dynamic_axes={"image": {0: "batch"}, "probabilities": {0: "batch"}},
        opset_version=17,
    )

    session = ort.InferenceSession(str(output_onnx), providers=["CPUExecutionProvider"])
    out = session.run(None, {"image": dummy.numpy().astype(np.float32)})[0]
    if not np.allclose(out.sum(axis=-1), 1.0, atol=1e-4):
        raise ValueError(f"ONNX output probabilities do not sum to 1.0: {out.sum(axis=-1)}")
    print(f"Verified ONNX export at {output_onnx} | output shape={out.shape} | classes={len(labels)}")
    return labels


def export_yolov8_cls(
    checkpoint_path: Path,
    id_to_sci: dict[str, str],
    img_size: int,
    output_onnx: Path,
) -> list[str]:
    """Export an Ultralytics YOLOv8-Cls .pt checkpoint to ONNX with exact model.names order."""
    from ultralytics import YOLO

    yolo = YOLO(str(checkpoint_path))
    names_map = yolo.names
    if isinstance(names_map, dict):
        ordered_ids = [str(names_map[idx]) for idx in sorted(names_map.keys())]
    else:
        ordered_ids = [str(n) for n in names_map]
    labels = [id_to_sci.get(cid, cid) for cid in ordered_ids]

    exported_path = Path(yolo.export(format="onnx", imgsz=img_size, simplify=True, opset=17))
    output_onnx.parent.mkdir(parents=True, exist_ok=True)
    if exported_path.resolve() != output_onnx.resolve():
        output_onnx.write_bytes(exported_path.read_bytes())
    print(f"Exported YOLOv8s-Cls ONNX to {output_onnx} | classes={len(labels)}")
    return labels


def main() -> None:
    parser = argparse.ArgumentParser(description="Export FungiColombia model to ONNX.")
    parser.add_argument("--backend", choices=["timm", "yolov8_cls"], required=True)
    parser.add_argument("--arch", type=str, default="pvt_v2_b2", help="timm model name if backend=timm")
    parser.add_argument("--checkpoint", type=Path, required=True)
    parser.add_argument("--catalog", type=Path, default=Path("mobile_flutter/assets/data/especies_colombia.json"))
    parser.add_argument("--img-size", type=int, default=224)
    parser.add_argument("--open-set-threshold", type=float, default=0.65)
    parser.add_argument("--quantize-int8", action="store_true", help="Also emit an INT8 dynamically quantized ONNX model.")
    parser.add_argument("--output", type=Path, default=Path("mobile_flutter/assets/models/fungicolombia.onnx"))
    args = parser.parse_args()

    catalog = json.loads(args.catalog.read_text(encoding="utf-8"))
    id_to_sci = {sp["id"]: sp["scientific_name"] for sp in catalog.get("species", [])}

    if args.backend == "yolov8_cls":
        labels = export_yolov8_cls(args.checkpoint, id_to_sci, args.img_size, args.output)
        # Ultralytics classification trains on /255.0 [0, 1] without ImageNet mean/std subtraction
        mean = [0.0, 0.0, 0.0]
        std = [1.0, 1.0, 1.0]
    else:
        labels = export_timm_or_torch(args.arch, args.checkpoint, id_to_sci, args.img_size, args.output)
        mean = [0.485, 0.456, 0.406]
        std = [0.229, 0.224, 0.225]

    final_model_path = args.output
    if args.quantize_int8:
        from onnxruntime.quantization import QuantType, quantize_dynamic

        int8_path = args.output.with_name(f"{args.output.stem}_int8.onnx")
        quantize_dynamic(
            model_input=str(args.output),
            model_output=str(int8_path),
            weight_type=QuantType.QUInt8,
        )
        final_model_path = int8_path
        fp32_mb = args.output.stat().st_size / (1024 * 1024)
        int8_mb = int8_path.stat().st_size / (1024 * 1024)
        print(f"Quantized INT8 ONNX saved to {int8_path} ({fp32_mb:.2f} MB -> {int8_mb:.2f} MB)")

    cfg = {
        "model_file": final_model_path.name,
        "backend": args.backend,
        "arch": args.arch,
        "input_size": [args.img_size, args.img_size],
        "crop_mode": "center_crop",
        "mean": mean,
        "std": std,
        "open_set_confidence_threshold": args.open_set_threshold,
        "labels": labels,
    }
    cfg_path = args.output.with_name(f"{args.output.stem}_config.json")
    cfg_path.write_text(json.dumps(cfg, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Wrote inference config to {cfg_path} (first 3 labels: {labels[:3]})")


if __name__ == "__main__":
    main()
