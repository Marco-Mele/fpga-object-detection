import os
import subprocess
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

VIVADO_BIN_DIR = r"C:\Xilinx\Vivado\2024.1\bin"

def run_command(cmd, cwd, desc):
    print(f"\n---> Running: {desc}...")
    result = subprocess.run(cmd, shell=True, cwd=cwd, stdout=sys.stdout, stderr=sys.stderr)
    if result.returncode != 0:
        print(f"[ERROR] {desc} failed with exit code {result.returncode}.")
        sys.exit(1)
    print(f"[OK] {desc} finished.")

def main():
    # 1. Determina il percorso dell'immagine di input
    input_img_path = sys.argv[1] if len(sys.argv) > 1 else "test_image.png"
    if not os.path.exists(input_img_path):
        print(f"[ERROR] Input image '{input_img_path}' not found.")
        if input_img_path == "test_image.png":
            print("Please run 'python generate_image.py' first to generate a random test image.")
        sys.exit(1)

    print(f"=== Connected Component Labeling Pipeline ===")
    print(f"Processing image: {input_img_path}")

    # Crea la directory 'sim' se non esiste
    if not os.path.exists("sim"):
        os.makedirs("sim")

    # Carica e binarizza l'immagine
    try:
        img = Image.open(input_img_path).convert("L")
        img_array = np.array(img)
    except Exception as e:
        print(f"[ERROR] Failed to load image: {e}")
        sys.exit(1)

    height, width = img_array.shape
    if width != 128 or height != 128:
        print(f"[WARNING] Resizing image from {width}x{height} to 128x128...")
        try:
            resample_filter = Image.Resampling.LANCZOS
        except AttributeError:
            resample_filter = Image.LANCZOS
        img = img.resize((128, 128), resample_filter)
    
    # Applica il filtro mediano per rimuovere il rumore ad alta frequenza della trama del nastro trasportatore
    print("Applying 3x3 Median Filter for noise reduction...")
    img = img.filter(ImageFilter.MedianFilter(size=3))
    img_array = np.array(img)

    # Scrivi input.hex in sim/input.hex
    hex_path = os.path.join("sim", "input.hex")
    with open(hex_path, "w") as f:
        for val in img_array.flatten():
            # Soglia a scala di grigi a 128
            f.write(f"{1 if val >= 128 else 0}\n")
    print(f"Binarized pixel data written to: {hex_path}")

    # 2. Esegui la simulazione Vivado RTL nella directory 'sim'
    print("\n=== Running Verilog RTL Simulation in 'sim/' ===")
    
    xvlog_path = os.path.join(VIVADO_BIN_DIR, "xvlog.bat")
    xelab_path = os.path.join(VIVADO_BIN_DIR, "xelab.bat")
    xsim_path = os.path.join(VIVADO_BIN_DIR, "xsim.bat")
    
    if not os.path.exists(xvlog_path):
        print(f"[ERROR] Vivado executable not found at '{VIVADO_BIN_DIR}'. Please update VIVADO_BIN_DIR in the script.")
        sys.exit(1)

    # Compila i file Verilog
    run_command(f'"{xvlog_path}" ../rtl/ccl_core.v ../tb/ccl_tb.v', "sim", "xvlog (Compilation)")
    
    # Elabora lo snapshot del design
    run_command(f'"{xelab_path}" -top ccl_tb -snapshot ccl_sim', "sim", "xelab (Elaboration)")
    
    # Esegui la simulazione (genera output.txt)
    run_command(f'"{xsim_path}" ccl_sim -R', "sim", "xsim (Simulation)")

    # 3. Analizza output.txt e sovrapponi i riquadri di delimitazione (bounding box)
    print("\n=== Parsing Simulation Output ===")
    out_txt_path = os.path.join("sim", "output.txt")
    if not os.path.exists(out_txt_path):
        print(f"[ERROR] Simulation output '{out_txt_path}' was not generated.")
        sys.exit(1)

    # Converti l'immagine ridimensionata in RGB per disegnarci sopra
    try:
        orig_img = img.convert("RGB")
        draw = ImageDraw.Draw(orig_img)
    except Exception as e:
        print(f"[ERROR] Failed to prepare drawing canvas: {e}")
        sys.exit(1)

    # Leggi output.txt contenente il flusso di etichette grezze dei pixel
    with open(out_txt_path, "r") as f:
        labels = [int(line.strip()) for line in f if line.strip()]
    
    if len(labels) != 16384:
        print(f"[ERROR] Expected 16384 labels in output.txt, but got {len(labels)}.")
        sys.exit(1)
        
    label_map = np.array(labels).reshape((128, 128))
    
    # Union-Find / Disjoint Set Union (DSU) per la risoluzione delle equivalenze
    parent = {}
    
    def find(i):
        path = []
        while parent[i] != i:
            path.append(i)
            i = parent[i]
        for node in path:
            parent[node] = i
        return i

    def union(i, j):
        root_i = find(i)
        root_j = find(j)
        if root_i < root_j:
            parent[root_j] = root_i
        elif root_i > root_j:
            parent[root_i] = root_j

    # Inizializza i puntatori dei genitori (parent pointers)
    unique_labels = np.unique(label_map)
    for L in unique_labels:
        if L > 0:
            parent[L] = L

    # Scansiona la mappa delle etichette e unisci le etichette non nulle adiacenti connesse a 8
    H, W = label_map.shape
    for y in range(H):
        for x in range(W):
            L = label_map[y, x]
            if L == 0:
                continue
            # Controlla i vicini connessi a 8 (il controllo in avanti è sufficiente)
            for dy, dx in [(0, 1), (1, -1), (1, 0), (1, 1)]:
                ny, nx = y + dy, x + dx
                if 0 <= ny < H and 0 <= nx < W:
                    M = label_map[ny, nx]
                    if M > 0 and M != L:
                        union(L, M)

    # Risolvi tutti gli alberi delle etichette
    resolved_map = np.zeros_like(label_map)
    for y in range(H):
        for x in range(W):
            L = label_map[y, x]
            if L > 0:
                resolved_map[y, x] = find(L)

    # Estrai i riquadri di delimitazione (bounding box) per ogni etichetta risolta
    resolved_boxes = {}
    unique_resolved = np.unique(resolved_map)
    for L in unique_resolved:
        if L == 0:
            continue
        ys, xs = np.where(resolved_map == L)
        xmin, xmax = int(np.min(xs)), int(np.max(xs))
        ymin, ymax = int(np.min(ys)), int(np.max(ys))
        resolved_boxes[L] = (xmin, xmax, ymin, ymax)

    print("Oggetti Rilevati (con filtro sulle dimensioni):")
    box_count = 0
    sorted_resolved_labels = sorted(resolved_boxes.keys())
    
    for label in sorted_resolved_labels:
        xmin, xmax, ymin, ymax = resolved_boxes[label]
        w = xmax - xmin + 1
        h = ymax - ymin + 1
        
        # Filtro sulle dimensioni (ignora piccoli granelli di rumore)
        if w < 5 or h < 5:
            continue
            
        box_count += 1
        print(f" - Oggetto {box_count} (Etichetta {label}): [{xmin}, {ymin}] -> [{xmax}, {ymax}] (Dimensioni: {w}x{h})")
        # Disegna il riquadro di delimitazione rosso
        draw.rectangle([xmin, ymin, xmax, ymax], outline="red", width=1)
        # Testo dell'etichetta
        draw.text((xmin, max(0, ymin - 10)), str(box_count), fill="green")
        
    print(f"Totale oggetti contati: {box_count}")

    # Determina il percorso di output a livello principale
    base_name = os.path.splitext(os.path.basename(input_img_path))[0]
    output_img_path = f"validated_{base_name}.png" if input_img_path != "test_image.png" else "validated_image.png"
    orig_img.save(output_img_path)
    print(f"Validated image with bounding boxes saved to: {output_img_path}")

    # 4. Mostra le immagini prima e dopo sullo schermo
    print("\nOpening 'Before' and 'After' images on screen...")
    try:
        if hasattr(os, "startfile"):
            os.startfile(input_img_path)
        else:
            before_img = Image.open(input_img_path)
            before_img.show(title="Before (Original)")
    except Exception as e:
        print(f"[WARNING] Could not open 'Before' image viewer: {e}")

    try:
        if hasattr(os, "startfile"):
            os.startfile(output_img_path)
        else:
            after_img = Image.open(output_img_path)
            after_img.show(title="After (Validated)")
    except Exception as e:
        print(f"[WARNING] Could not open 'After' image viewer: {e}")

    print("\nPipeline execution complete!")

if __name__ == "__main__":
    main()
