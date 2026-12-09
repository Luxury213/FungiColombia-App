"""Export trained PyTorch / timm / YOLOv8s-Cls checkpoints to ONNX for offline mobile inference.

Generates:
1. `<model_name>.onnx` (opset 17, verified with onnxruntime on dummy tensor)
2. `<model_name>_config.json` (input size, normalization, class labels, Open-Set threshold)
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
    num_classes: int,
    img_size: int,
    output_onnx: Path,
) -> None:
    """Load a timm/torchvision checkpoint and export it to ONNX."""
    import timm

    model = timm.create_model(arch, pretrained=False, num_classes=num_classes)
    state = torch.load(checkpoint_path, map_location="cpu", weights_only=True)
    if isinstance(state, dict) and "state_dict" in state:
        state = state["state_dict"]
    elif isinstance(state, dict) and "model_state_dict" in state:
        state = state["model_state_dict"]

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
    print(f"Verified ONNX export at {output_onnx} | output shape={out.shape}")


def export_yolov8_cls(checkpoint_path: Path, img_size: int, output_onnx: Path) -> None:
    """Export an Ultralytics YOLOv8-Cls .pt checkpoint to ONNX."""
    from ultralytics import YOLO

    yolo = YOLO(str(checkpoint_path))
    exported_path = Path(yolo.export(format="onnx", imgsz=img_size, simplify=True, opset=17))
    output_onnx.parent.mkdir(parents=True, exist_ok=True)
    if exported_path.resolve() != output_onnx.resolve():
        output_onnx.write_bytes(exported_path.read_bytes())
    print(f"Exported YOLOv8s-Cls ONNX to {output_onnx}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Export FungiColombia model to ONNX.")
    parser.add_argument("--backend", choices=["timm", "yolov8_cls"], required=True)
    parser.add_argument("--arch", type=str, default="mobilenetv2_100", help="timm model name if backend=timm")
    parser.add_argument("--checkpoint", type=Path, required=True)
    parser.add_argument("--catalog", type=Path, default=Path("mobile_flutter/assets/data/especies_colombia.json"))
    parser.add_argument("--img-size", type=int, default=224)
    parser.add_argument("--open-set-threshold", type=float, default=0.65)
    parser.add_argument("--quantize-int8", action="store_true", help="Also emit an INT8 dynamically quantized ONNX model.")
    parser.add_argument("--output", type=Path, default=Path("mobile_flutter/assets/models/fungicolombia.onnx"))
    args = parser.parse_args()

    catalog = json.loads(args.catalog.read_text(encoding="utf-8"))
    labels = [sp["scientific_name"] for sp in catalog.get("species", [])]

    if args.backend == "yolov8_cls":
        export_yolov8_cls(args.checkpoint, args.img_size, args.output)
    else:
        export_timm_or_torch(args.arch, args.checkpoint, len(labels), args.img_size, args.output)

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
        "mean": [0.485, 0.456, 0.406],
        "std": [0.229, 0.224, 0.225],
        "open_set_confidence_threshold": args.open_set_threshold,
        "labels": labels,
    }
    cfg_path = args.output.with_name(f"{args.output.stem}_config.json")
    cfg_path.write_text(json.dumps(cfg, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Wrote inference config to {cfg_path}")


if __name__ == "__main__":
    main()
