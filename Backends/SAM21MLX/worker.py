import argparse
import json
import sys
from pathlib import Path

import cv2
import numpy as np


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", required=True)
    parser.add_argument("--weights", required=True)
    parser.add_argument("--image", required=True)
    parser.add_argument("--points", required=True)
    parser.add_argument("--mask", required=True)
    parser.add_argument("--cutout", required=True)
    args = parser.parse_args()

    sys.path.insert(0, str(Path(args.source_root)))
    from sam2.build import build_model
    from sam2.predictor import SAM2ImagePredictor

    image = cv2.imread(args.image, cv2.IMREAD_COLOR)
    if image is None:
        raise ValueError("Could not decode input image")
    height, width = image.shape[:2]
    prompts = json.loads(args.points)
    coordinates = np.array([[p["x"] * width, p["y"] * height] for p in prompts], dtype=np.float32)
    labels = np.array([1 if p["label"] == "foreground" else 0 for p in prompts], dtype=np.int32)

    predictor = SAM2ImagePredictor(build_model("small", args.weights))
    predictor.set_image(cv2.cvtColor(image, cv2.COLOR_BGR2RGB))
    masks, scores, _ = predictor.predict(point_coords=coordinates, point_labels=labels)
    logits = masks[int(np.argmax(scores))]
    binary = (1.0 / (1.0 + np.exp(-np.clip(logits, -30, 30))) > 0.5).astype(np.uint8) * 255
    cutout = cv2.cvtColor(image, cv2.COLOR_BGR2BGRA)
    cutout[:, :, 3] = binary
    if not cv2.imwrite(args.mask, binary) or not cv2.imwrite(args.cutout, cutout):
        raise OSError("Could not write processor output")


if __name__ == "__main__":
    main()
