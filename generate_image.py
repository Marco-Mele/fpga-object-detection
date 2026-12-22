import numpy as np
from PIL import Image
import random
import sys
import os

def boxes_overlap(box1, box2, margin=4):
    """Verifica se box1 si sovrappone a box2 includendo un margine di sicurezza."""
    x1, y1, x2, y2 = box1
    u1, v1, u2, v2 = box2
    return not (x2 + margin < u1 or u2 + margin < x1 or y2 + margin < v1 or v2 + margin < y1)

def generate_random_image(width=128, height=128, output_path="test_image.png"):
    img = np.zeros((height, width), dtype=np.uint8)
    placed_boxes = []
    
    # Decide il numero di forme (da 2 a 5)
    num_shapes = random.randint(2, 5)
    print(f"Generating {num_shapes} random non-overlapping shapes (128x128)...")

    shape_types = ["rectangle", "circle", "ushape"]

    for i in range(num_shapes):
        placed = False
        attempts = 0
        # Tenta di posizionare la forma senza sovrapposizioni
        while not placed and attempts < 100:
            attempts += 1
            shape_type = random.choice(shape_types)
            
            if shape_type == "rectangle":
                w = random.randint(16, 28)
                h = random.randint(16, 28)
                x = random.randint(2, width - w - 2)
                y = random.randint(2, height - h - 2)
                box = (x, y, x + w - 1, y + h - 1)
                
                # Controlla la sovrapposizione con un margine di sicurezza di 8px
                if any(boxes_overlap(box, pb, margin=8) for pb in placed_boxes):
                    continue
                
                # Disegna il rettangolo
                img[y:y+h, x:x+w] = 255
                placed_boxes.append(box)
                placed = True
                print(f" - Placed Rectangle at [{x}, {y}] to [{x+w-1}, {y+h-1}]")

            elif shape_type == "circle":
                r = random.randint(8, 14)
                cx = random.randint(r + 2, width - r - 2)
                cy = random.randint(r + 2, height - r - 2)
                box = (cx - r, cy - r, cx + r, cy + r)
                
                if any(boxes_overlap(box, pb, margin=8) for pb in placed_boxes):
                    continue
                
                # Disegna il cerchio
                y_indices, x_indices = np.ogrid[:height, :width]
                mask = (x_indices - cx)**2 + (y_indices - cy)**2 <= r**2
                img[mask] = 255
                placed_boxes.append(box)
                placed = True
                print(f" - Placed Circle at center ({cx}, {cy}) with radius {r}")

            elif shape_type == "ushape":
                # Parametri della forma a U
                uw = random.randint(36, 48)
                uh = random.randint(24, 32)
                ux = random.randint(2, width - uw - 2)
                uy = random.randint(2, height - uh - 2)
                box = (ux, uy, ux + uw - 1, uy + uh - 1)
                
                if any(boxes_overlap(box, pb, margin=8) for pb in placed_boxes):
                    continue
                
                # Parti della forma a U: lato sinistro, lato destro, barra inferiore
                leg_w = random.randint(6, 8)
                bot_h = random.randint(6, 8)
                
                # Lato sinistro
                img[uy:uy+uh, ux:ux+leg_w] = 255
                # Lato destro
                img[uy:uy+uh, ux+uw-leg_w:ux+uw] = 255
                # Collegamento inferiore
                img[uy+uh-bot_h:uy+uh, ux:ux+uw] = 255
                
                placed_boxes.append(box)
                placed = True
                print(f" - Placed U-Shape at [{ux}, {uy}] to [{ux+uw-1}, {uy+uh-1}]")

    pil_img = Image.fromarray(img)
    pil_img.save(output_path)
    print(f"Random image successfully saved to: {output_path}")
    
    # Apri l'immagine sullo schermo per conferma visiva
    try:
        if hasattr(os, "startfile"):
            os.startfile(output_path)
        else:
            pil_img.show(title="Generated Random Image")
    except Exception as e:
        print(f"[WARNING] Could not open image viewer: {e}")

if __name__ == "__main__":
    out_file = sys.argv[1] if len(sys.argv) > 1 else "test_image.png"
    generate_random_image(output_path=out_file)
