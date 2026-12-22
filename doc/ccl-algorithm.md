# Labelling algorithm: detailed explanation

> A closer look at `design.md` §2. It adds no rule: it explains with a diagram, a short proof and worked examples why the single-pass labeller of `rtl/ccl_bbox.v` gives the result PR5–PR10 of `requirements.md` ask for. If the documents disagree, `requirements.md` and `design.md` win.

## 1. In one sentence

The labeller gives every object pixel a provisional label as it arrives, records every time two labels turn out to belong to the same object (union-find), grows one box per label, and at the end of the frame folds every box into the box of its object in a single backward pass.

## 2. The decision for one pixel

The labeller sees the pixels in raster order. For the current pixel P it knows the labels of the four neighbours already visited:

```
NW  N  NE
W   P
```

```mermaid
flowchart TD
    START(["pixel P arrives"]) --> FG{"P is an object pixel?"}
    FG -- "no" --> BG(["label 0"])
    FG -- "yes" --> N{"N labelled?"}
    N -- "yes" --> TAKEN(["label of N<br/>(W, NW, NE are already in its class)"])
    N -- "no" --> NE{"NE labelled?"}
    NE -- "no" --> WNW{"W or NW labelled?"}
    WNW -- "yes" --> TAKEW(["label of W, or of NW"])
    WNW -- "no" --> NEW(["new label<br/>(or overflow, PR10)"])
    NE -- "yes" --> BOTH{"W or NW labelled,<br/>with a different label?"}
    BOTH -- "no" --> TAKENE(["label of NE"])
    BOTH -- "yes" --> MERGE(["label of NE, and merge<br/>the two classes (input paused)"])
```

Every labelled pixel then extends the box of its label: `xmin`, `xmax`, `ymin`, `ymax` grow to include it.

## 3. Why one merge per pixel is enough

With four neighbours, one could expect up to three merges per pixel. One is enough, because some neighbours are always in the same class already:

- **NW and N** are next to each other in the previous row: when N was labelled, NW was its west neighbour.
- **N and NE** likewise: when NE was labelled, N was its west neighbour.
- **W and N** touch diagonally: when W was labelled, N was its north-east neighbour.
- **W and NW** are one above the other: when W was labelled, NW was its north neighbour, so W took exactly the label of NW.

So if N is labelled, every labelled neighbour is in its class and no merge is needed. If N is not labelled, W and NW count as one, and the only pair that can be in two classes is NE with W/NW. That is the single merge, and it happens only when NE is labelled, W or NW is labelled, and their labels differ.

## 4. Merging: union-find with smaller roots

Each label has a parent in the table `parent[]`; a label whose parent is itself is a *root*, and two labels are in the same object when they reach the same root. To merge, the labeller pauses the input, follows the parents of both labels until it reaches both roots (one step per cycle), and points the larger root at the smaller one.

New labels are numbered upwards and a root is only ever pointed at a smaller root, so:

> **I1:** `parent[i] <= i` for every label.

From I1 two facts follow:

- the root of an object is its **smallest label**;
- the smallest label of an object is the one its **first pixel in raster order** received: that pixel has no labelled neighbour of the same object, so it opened a new label, and labels are numbered in arrival order. Listing the roots by label therefore lists the objects in raster order of their first pixel, as PR8 asks (and as `scipy.ndimage.label` does).

## 5. Resolving the boxes in one backward pass

At the end of the frame each label has its own box, and each object is a tree of labels. The box of the object is the union of the boxes in its tree. The labeller visits the labels **from the highest to the lowest** and merges the box of every non-root label into the box of its parent.

Why one pass is enough: by I1, all children of a label `i` have a number greater than `i`, so they are visited before `i`. When `i` is visited, its box already contains the boxes of its whole subtree, and pushing it into the parent carries all of it. At the end, the box of every root covers its whole object (I2).

Visiting the labels upwards would fail. With `parent[3] = 2` and `parent[2] = 1`, the upward order merges box 2 into box 1 before box 3 has reached box 2, and the pixels of label 3 are lost.

## 6. Worked example

The 2 x 3 image below holds one object (`#` = object pixel):

```
#.#
.#.
```

| Step | Pixel | Neighbours | Decision | Tables after the step |
|---|---|---|---|---|
| 1 | (0, 0) | none | new label 1 | `parent[1] = 1`, box 1 = x 0–0, y 0–0 |
| 2 | (2, 0) | W (1, 0) is background | new label 2 | `parent[2] = 2`, box 2 = x 2–2, y 0–0 |
| 3 | (1, 1) | N background, NE = 2, NW = 1 | label 2, merge 2 and 1 | `parent[2] = 1`, box 2 = x 1–2, y 0–1 |
| 4 | resolve label 2 | parent 1 | box 1 ∪= box 2 | box 1 = x 0–2, y 0–1 |
| 5 | resolve label 1 | root | keeps its box | |
| 6 | scan | root 1 passes a 1 x 1 filter, label 2 is not a root | object 1 | then the closing word: 1 object, 2 labels |

With the default 5 x 5 filter the same image gives no object and a closing word with count 0 (PR7, PR9).

## 7. The minimal north-east case

The case that broke the backup core of the university version (K8):

```
..#
.##
#.#
```

The pixel (0, 2) has only one labelled neighbour, its north-east (1, 1). If the north-east label is read one cycle late, (0, 2) gets a new label and the object is reported twice. The labeller reads the north-east label from the line buffer one pixel in advance, so (0, 2) takes label 1 and the result is one object with box x 0–2, y 0–2. This case is in the test suite (`ne_minimal`).

## 8. Cost in clock cycles

| Phase | Cycles |
|---|---|
| Labelling | 1 per pixel |
| Merge | 2 plus the number of parent steps to reach both roots |
| Resolve | 2 per label in use |
| Output | 2 per label in use, plus pauses requested by the receiver |
| Closing word | 1 |

On a 1024 x 1024 photo the labeller receives one pixel for every 64 input pixels, after the 8 x 8 downscale, so its merges and its end-of-frame work hide behind the input: the whole frame takes the 1,048,576 cycles of the input plus a short tail.

## 9. Capacity

The tables hold 1023 provisional labels (10-bit labels, 0 is background). When a pixel needs a new label and none is left, the pixel is dropped and the frame is flagged as overflow (PR10): the closing word is still sent, with bit 55 set, and the host knows the boxes of that frame are not valid. A 128 x 128 image can need up to 4096 labels (one isolated pixel every other row and column); the eight test photos need at most 15.
