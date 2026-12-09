import cairosvg
import os
import xml.etree.ElementTree as ET

ET.register_namespace("", "http://www.w3.org/2000/svg")  # prevents ns0:

# SVG file
svg_file = "icon.svg"

# Base sizes for macOS iconset
sizes = [16, 32, 64, 128, 256, 512]

# Make folders
iconset_folder = "Widgies.iconset"
os.makedirs(iconset_folder, exist_ok=True)
os.makedirs("assets", exist_ok=True)

# Generate PNGs
for size in sizes:
    # Base PNG
    cairosvg.svg2png(url=svg_file, write_to=f"{iconset_folder}/icon_{size}x{size}.png", output_width=size, output_height=size)

    # Retina PNG (@2x)
    retina_size = size * 2
    cairosvg.svg2png(url=svg_file, write_to=f"{iconset_folder}/icon_{size}x{size}@2x.png", output_width=retina_size, output_height=retina_size)

# Convert iconset to .icns in assets/
os.system(f"iconutil -c icns -o assets/Widgies.icns {iconset_folder}")
