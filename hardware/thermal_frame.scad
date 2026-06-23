// ---------------------------------------------
// Two-part friction-fit box, built from the original
// thermal_frame face.
//
//   * Frame (window) end  : the original frame, kept open
//                           (central window + two side slots)
//   * Solid end           : plain closed 2 mm wall
//   * Telescoping joint    : two nested ~1 mm walls, flush exterior
//
// Assembled exterior : 88 (X) x 77 (Y) x 99 (Z) mm
// Standard walls     : 2 mm everywhere
// Split              : 66 mm from the window face (offset)
//
// Original single-face design is preserved in
//   thermal_frame_original.scad
// ---------------------------------------------

// =================== RENDER SELECT ===================
// "exploded"  - both halves pulled apart (preview)
// "assembled" - both halves seated together (fit check)
// "frame"     - window half only  -> export STL, print WINDOW FACE DOWN
// "base"      - solid  half only  -> export STL, print SOLID  FACE DOWN
part = "exploded";

// =================== BOX EXTERIOR (assembled) =======
box_x   = 88;    // width  (X)  -- was outer_w
box_y   = 77;    // depth  (Y)  -- was outer_h
box_z   = 99;    // height (Z)  -- total assembled height
outer_r = 2;     // exterior (vertical) corner radius -- 2 mm to match edge_r
edge_r  = 2;     // top/bottom horizontal edge fillet radius (3D rounded edges)

wall    = 2;     // standard wall thickness (every wall)

// =================== WINDOW FACE (from original) ====
window_w = 77.5;    // was inner_w  (finalized in thermal_frame_original)
window_h = 54.25;   // was inner_h  (finalized in thermal_frame_original)
slots    = false;   // two side slots flanking the window -- not needed
slot_w   = 2.25;    // slot width  (into the wall, X)  -- only used if slots=true
slot_l   = 32;      // slot length (Y)                 -- only used if slots=true

// =================== SPLIT + FRICTION JOINT =========
split_from_frame = 66;    // split-plane distance from the window face
overlap          = 10;    // telescoping lip depth (how far they nest)
joint_wall       = 1;     // nominal wall of each side at the joint (1 + 1 = 2)
clearance        = 0.15;  // radial friction gap (taken from the inner lip; FDM-tuned)
vclear           = 0.2;   // tiny vertical gap so the skirt seats on the ledge,
                          // not on the lip tip

// =================== USB-C PORT (solid half) ========
usb_port = true;    // cut the USB-C cable pass-through in the solid half
usb_w    = 11.0;    // opening width  (X)  -- 10.5 nominal + 0.5 (fit-tested)
usb_h    = 6.0;     // opening height (Z)  -- 5.5  nominal + 0.5 (fit-tested)
usb_floor_gap = 13; // gap from the interior floor to the port's floor-side (lower) edge
usb_face = 1;       // which 88-wide wall: +1 = +Y side, -1 = -Y side

// =================== Pi ZERO 2 W MOUNT (solid half) ==
pi_mount   = true;   // snap-in standoffs for a Pi Zero 2 W (65 x 30 board)
pi_hole_dx = 23;     // hole spacing across the 30 mm width  -> along X
pi_hole_dy = 58;     // hole spacing along the 65 mm length  -> along Y (the 73 mm dim)
pi_cx      = -23;    // board-center X: 4 mm gap to the -X wall (matches the short ends)
pi_cy      = 0;      // board-center Y: centered in the 73 mm dimension
standoff_h = 5;      // board sits 5 mm above the inner floor
board_t    = 1.5;    // Pi PCB thickness (snap barb catches just past this)
show_board = false;  // preview aid only: ghost Pi outline (never in the STL)

// =================== ZIP-TIE MOUNTS (solid half) ====
ziptie_mounts = true;          // printed cable-tie anchors in the open +X lane
ziptie_x      = 33;            // X of the anchor row (near the +X wall, opposite the Pi)
ziptie_ys     = [-22, 0, 22];  // Y positions along the wire run

// =================== INTERNALS ======================
$fn = 64;
ov  = 0.05;               // tiny overlap so slots merge cleanly with the window

split_z = split_from_frame;   // window face at Z=0, so the split sits here
lip_bot = split_z - overlap;  // bottom of the telescoping band

// ---- 2D profiles (all centered on the origin) ----
module rrect(w, h, r) {
    offset(r = r) offset(r = -r)
        square([w, h], center = true);
}
module outer_profile() { rrect(box_x, box_y, outer_r); }            // exterior 88 x 77
module inner_profile() { offset(r = -wall)       outer_profile(); } // main cavity (2 mm wall)
module mid_profile()   { offset(r = -joint_wall) outer_profile(); } // 1 mm in: skirt inner face
module lip_profile()   { offset(r = -(joint_wall + clearance))     // lip outer face (with gap)
                              outer_profile(); }

// The window + two side slots cut through the frame face (unchanged from original).
module window() {
    union() {
        square([window_w, window_h], center = true);            // central opening
        if (slots) {
            translate([-(window_w/2 + slot_w/2 - ov), 0])       // left slot
                square([slot_w + ov, slot_l], center = true);
            translate([ (window_w/2 + slot_w/2 - ov), 0])       // right slot
                square([slot_w + ov, slot_l], center = true);
        }
    }
}

// USB-C pass-through (stadium / flattened-oval opening) --------------------
module usb_stadium_2d(w, h) {
    r = h / 2;
    hull() {
        translate([-(w/2 - r), 0]) circle(r = r);
        translate([ (w/2 - r), 0]) circle(r = r);
    }
}
// Cut through one 88-wide wall of the solid half: centered in X, floor-side
// edge usb_floor_gap above the interior floor (low on the wall).
module usb_cutout() {
    r     = usb_h / 2;
    cz    = floor_z - usb_floor_gap - r; // Z center; floor-side edge usb_floor_gap above floor
    depth = wall + 2 * ov;               // through the 2 mm wall
    mirror([0, usb_face < 0 ? 1 : 0, 0])
        translate([0, box_y/2 - wall - ov, cz])
            rotate([-90, 0, 0])          // extrude direction (+Z) -> +Y
                linear_extrude(depth)
                    usb_stadium_2d(usb_w, usb_h);
}

// Pi Zero 2 W snap-in standoff: support shoulder + split barbed peg ---------
// Prints upright (pegs point up into the cavity, no supports). The split lets
// the two halves squeeze in through the 2.75 mm board hole, then spring back.
floor_z = box_z - wall;   // inner face of the closed (bottom) end

module snap_standoff() {
    peg_d  = 2.4;     // shaft through the 2.75 mm Pi hole (slip fit)
    barb_d = 3.1;     // barb catch ~0.35 mm/side -> compresses through, springs back
    barb_h = 2.0;
    slot_w = 0.9;     // flex slot
    sh_d   = 5.0;     // support shoulder the board rests on
    difference() {
        union() {
            translate([0,0,-ov]) cylinder(h = standoff_h + ov, d = sh_d);          // shoulder
            translate([0,0, standoff_h])          cylinder(h = board_t, d = peg_d); // shaft
            translate([0,0, standoff_h+board_t])  cylinder(h = barb_h, d1 = barb_d, d2 = 1.0); // barb
        }
        slot_bot = standoff_h - 2;                          // run the slot into the shoulder for flex
        slot_top = standoff_h + board_t + barb_h + ov;
        translate([0,0,(slot_bot+slot_top)/2])
            cube([slot_w, barb_d + 1, slot_top - slot_bot], center = true);
    }
}
module pi_standoffs() {
    for (sx = [-1, 1], sy = [-1, 1])
        translate([pi_cx + sx*pi_hole_dx/2, pi_cy + sy*pi_hole_dy/2, floor_z])
            rotate([180, 0, 0])          // flip so the peg grows down into the cavity
                snap_standoff();
}
// preview-only ghost board (30 along X, 65 along Y) at seating height
module pi_ghost() {
    color([0.1, 0.5, 0.1, 0.4])
        translate([pi_cx, pi_cy, floor_z - standoff_h - board_t])
            linear_extrude(board_t) square([30, 65], center = true);
}

// Zip-tie anchor: a printable "staple" -- thread a tie through the tunnel (X axis),
// loop it over the harness, cinch. Prints upright; the bar bridges ~6 mm (no supports).
module ziptie_mount() {
    tw = 6; th = 3; bt = 2; lx = 4; lw = 2;   // tunnel W(Y) x H(Z), bar thk, X length, leg width
    translate([-lx/2, -(tw/2+lw), -ov]) cube([lx, lw, th+ov]);    // -Y leg
    translate([-lx/2,  (tw/2),    -ov]) cube([lx, lw, th+ov]);    // +Y leg
    translate([-lx/2, -(tw/2+lw),  th]) cube([lx, tw+2*lw, bt]);  // bar over the tunnel
}
module ziptie_mounts_all() {
    for (y = ziptie_ys)
        translate([ziptie_x, y, floor_z])
            rotate([180, 0, 0])
                ziptie_mount();
}

// =================== PARTS ==========================

// Window half: window face at Z=0, full wall up to the lip band, then the inner lip.
module frame_piece() {
    // window face plate (Z 0..wall) with the window + slots removed
    difference() {
        linear_extrude(wall) outer_profile();
        translate([0, 0, -ov])
            linear_extrude(wall + 2*ov) window();
    }
    // full 2 mm wall ring, Z 0 .. lip_bot  (top forms the seating ledge)
    linear_extrude(lip_bot)
        difference() { outer_profile(); inner_profile(); }
    // inner telescoping lip (outer face set in by joint_wall+clearance),
    // Z lip_bot .. split_z - vclear
    translate([0, 0, lip_bot])
        linear_extrude(overlap - vclear)
            difference() { lip_profile(); inner_profile(); }
}

// Solid half: full wall + closed end, plus the outer skirt that wraps the lip.
module base_piece() {
    difference() {
        union() {
            // solid end plate (Z box_z-wall .. box_z)
            translate([0, 0, box_z - wall])
                linear_extrude(wall) outer_profile();
            // full 2 mm wall ring, Z split_z .. box_z
            translate([0, 0, split_z])
                linear_extrude(box_z - split_z)
                    difference() { outer_profile(); inner_profile(); }
            // outer skirt (outer 1 mm), Z lip_bot .. split_z -- slides over the lip
            translate([0, 0, lip_bot])
                linear_extrude(overlap)
                    difference() { outer_profile(); mid_profile(); }
            // Pi Zero 2 W snap-in standoffs rising from the inner floor
            if (pi_mount) pi_standoffs();
            // zip-tie anchors in the open lane opposite the Pi
            if (ziptie_mounts) ziptie_mounts_all();
        }
        // USB-C cable pass-through in one side wall
        if (usb_port) usb_cutout();
    }
}

// =================== ROUNDED EDGES ==================
// edge_r fillet on the top (solid end) and bottom (window end) outer edges.
// round_mask() is the full outer envelope, rounded ONLY at those two ends;
// intersecting a part rounds its end edges while leaving the telescoping
// joint and every interior feature untouched.
module rounded_cap_top() {
    minkowski() {
        translate([0, 0, box_z - edge_r - ov])
            linear_extrude(ov) offset(r = -edge_r) outer_profile();
        sphere(r = edge_r, $fn = 32);
    }
}
module rounded_cap_bottom() {
    minkowski() {
        translate([0, 0, edge_r])
            linear_extrude(ov) offset(r = -edge_r) outer_profile();
        sphere(r = edge_r, $fn = 32);
    }
}
module round_mask() {
    union() {
        translate([0, 0, edge_r])
            linear_extrude(box_z - 2 * edge_r) outer_profile();
        rounded_cap_top();
        rounded_cap_bottom();
    }
}
module rounded_frame() { intersection() { frame_piece(); round_mask(); } }
module rounded_base()  { intersection() { base_piece();  round_mask(); } }

// =================== OUTPUT =========================
if (part == "frame") {
    color("LightBlue") rounded_frame();
} else if (part == "base") {
    color("Salmon") rounded_base();
} else if (part == "assembled") {
    color("LightBlue") rounded_frame();
    color("Salmon")    rounded_base();
} else { // "exploded"
    color("LightBlue") rounded_frame();
    color("Salmon")    translate([0, 0, 30]) rounded_base();
}

// preview aid: ghost Pi outline over the standoffs (set -D show_board=true)
if (show_board && (part == "base" || part == "assembled")) pi_ghost();
