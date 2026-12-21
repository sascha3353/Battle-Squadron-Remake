#!/usr/bin/env python3
"""
Split a large worldmap image (2800px wide, variable height) into 2800x2800 tiles
and save them as PNG files. Accepts any image format Pillow supports (PNG, TIFF, etc.).

The worldmap scrolls top-down (the view moves downward), so tile_00
starts at the BOTTOM of the source image. This way tile_00 is what
appears first as scrolling begins from the initial offset below the screen.

Usage:
    python3 scripts/split_worldmap.py [--input worldmap/input/worldmap.png] [--output worldmap/] [--tile-size 2800]
"""

import argparse
import os
import sys
import math

try:
    from PIL import Image
except ImportError:
    print("Error: Pillow (PIL) is required. Install with: pip install Pillow")
    sys.exit(1)

# Disable decompression bomb protection — the worldmap is a known large image.
Image.MAX_IMAGE_PIXELS = None


def split_worldmap(
    input_path: str,
    output_dir: str,
    tile_size: int = 2800,
    dry_run: bool = False,
) -> None:
    """Split a worldmap image into tiles and generate .import files."""

    input_path = os.path.abspath(input_path)
    output_dir = os.path.abspath(output_dir)

    if not os.path.exists(input_path):
        print(f"Error: input file not found: {input_path}")
        sys.exit(1)

    print(f"Opening: {input_path}")
    img = Image.open(input_path)
    # Ensure RGBA so PNG output is consistent regardless of input format
    if img.mode != "RGBA":
        img = img.convert("RGBA")
    width, height = img.size

    tile_width = width
    tile_height = tile_size
    num_tiles = math.ceil(height / tile_height)

    print(f"Image: {width}x{height} px")
    print(f"Tile size: {tile_width}x{tile_height} px")
    print(f"Number of tiles: {num_tiles}")
    print(f"Output directory: {output_dir}")
    print()
    print("Note: reading bottom-to-top (tile_00 = bottom of source image)")
    print()

    if dry_run:
        print("DRY RUN — no files will be written")
        print()

    os.makedirs(output_dir, exist_ok=True)

    # Create .gdignore in the source directory so Godot skips importing the large source file
    src_dir = os.path.dirname(input_path)
    gdignore_path = os.path.join(src_dir, ".gdignore")
    if not os.path.exists(gdignore_path):
        try:
            open(gdignore_path, "w").close()
            print(f"Created: {gdignore_path}")
        except OSError:
            pass

    for i in range(num_tiles):
        # Read from the bottom of the image upward
        bottom_of_tile = height - i * tile_height
        top_of_tile = max(bottom_of_tile - tile_height, 0)
        actual_tile_height = bottom_of_tile - top_of_tile

        tile_name = f"tile_{i:02d}.png"
        tile_path = os.path.join(output_dir, tile_name)

        print(f"  [{i:2d}/{num_tiles - 1}] {tile_name}: y={top_of_tile}-{bottom_of_tile} ({actual_tile_height}px)")

        if dry_run:
            continue

        # Crop the tile
        tile_img = img.crop((0, top_of_tile, tile_width, bottom_of_tile))

        # If the topmost tile is shorter than tile_size, pad it with black
        if actual_tile_height < tile_height:
            padded = Image.new("RGBA", (tile_width, tile_height), (0, 0, 0, 255))
            # Place the tile content at the BOTTOM of the padded image
            padded.paste(tile_img, (0, tile_height - actual_tile_height))
            tile_img = padded
            print(f"           (padded at top to {tile_height}px with black)")

        # Save the tile (no .import file needed — Godot auto-generates it on import)
        tile_img.save(tile_path, "PNG")
        print(f"           saved: {tile_path}")

    print()
    if not dry_run:
        print("Done! Tiles and .import files generated.")
        print()
        print("Next steps:")
        print("  1. Open the Godot project — it will re-import the new tiles automatically")
        print("  2. The worldmap_background.gd script now auto-detects tile count, so no config changes needed")
    else:
        print("Dry run complete. No files were written.")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Split a large worldmap image into 2800x2800 PNG tiles"
    )
    parser.add_argument(
        "--input",
        default="worldmap/input/worldmap.tiff",
        help="Path to the source worldmap image — PNG or TIFF (default: worldmap/input/worldmap.tiff)",
    )
    parser.add_argument(
        "--output",
        default="worldmap/",
        help="Output directory for tiles (default: worldmap/)",
    )
    parser.add_argument(
        "--tile-size",
        type=int,
        default=2800,
        help="Tile height in pixels (default: 2800)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Preview what would be done without writing files",
    )

    args = parser.parse_args()
    split_worldmap(args.input, args.output, args.tile_size, args.dry_run)


if __name__ == "__main__":
    main()