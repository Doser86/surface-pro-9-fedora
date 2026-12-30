# SPDX-License-Identifier: GPL-2.0
# Insert the MIPI clock-lane gate (MIPI_CTRL00 0x4800, bit 5) into ov5693_sensor_init().
# Without it the OV5693 on IPU6 Surface devices (Surface Pro 9) streams no frames.
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if "0x4800" in s:
    print("ov5693-surface: driver already sets 0x4800 - nothing to do")
    sys.exit(0)
anchor = "\tret = ov5693_mode_configure(ov5693);\n"
if s.count(anchor) != 1:
    print("ov5693-surface: could not find the place to patch (found %d) - aborting" % s.count(anchor))
    sys.exit(1)
fix = ("\t/* Surface Pro 9 / IPU6: gate MIPI clock lane while idle (0x4800 bit 5), else no frames */\n"
       "\tret = cci_update_bits(ov5693->regmap, CCI_REG8(0x4800), BIT(5), BIT(5), NULL);\n"
       "\tif (ret)\n\t\treturn dev_err_probe(ov5693->dev, ret, \"mipi ctrl error\\n\");\n\n")
open(p, "w", encoding="utf-8").write(s.replace(anchor, fix + anchor))
print("ov5693-surface: MIPI clock-lane gate applied")
