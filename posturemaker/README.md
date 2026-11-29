# Posture maker exports

Superadmin-only reference tool for designing ragdoll postures (involuntary
movement after head trauma, falls, unconsciousness, etc.).

Open it from your console:

```
hg_posturemaker
```

The command is a server concommand and silently ignores everyone below
superadmin.

## Controls

- Left click a joint marker: select that limb.
- Right-drag in the view: rotate the selected limb.
- Middle-drag: orbit the camera.
- Shift + mouse wheel: zoom.
- The sliders fine-tune pitch / yaw / roll.

## Buttons

- Switch Model: male / female preview.
- Copy Mirrored Angles: mirror the selected limb to its opposite.
- Transfer To Other Model: copy this model's pose to the other preview.
- Reset Selected Limb / Reset Entire Pose: undo.
- Apply Copied Preset: paste a `postureOffsets` block from the clipboard.
- Copy Angles: copy the export block to the clipboard.
- Export To Log: save `posture_<date>_<steamid>.txt` into this folder (or
  `garrysmod/data/posturemaker/` if the addon folder is not writable).

## Force the baked-in pose

```
hg_posture_force       toggle
hg_posture_force 1|0   explicit on / off
```

Superadmin-only. While on, every unconscious player and organism NPC is driven
into the exported pose (the angles baked into
`lua/homigrad/posturemaker/sv_posture_force.lua`).

Use the exported files as examples for how the posture should look; the exact
angles are what needs to be implemented in the organism code.
