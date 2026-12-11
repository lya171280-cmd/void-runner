#!/usr/bin/env python3
"""
curate.py — rebuild the curated, game-ready asset set from art/kenney/.

Takes the 3000-file Kenney CC0 library (fetched with tools/fetch_assets.py) and copies
the ~260 assets the game actually uses into art/sprites, art/ui, art/digits and
audio/sfx under simple names. Also rewrites art/curated_manifest.json, which maps
every curated file back to its original Kenney path.

    python3 tools/curate.py
"""
import os, shutil, json

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
K = os.path.join(ROOT, "art", "kenney")
SP = os.path.join(ROOT, "art", "sprites")
UI = os.path.join(ROOT, "art", "ui")
SFX = os.path.join(ROOT, "audio", "sfx")

S = "Space_Shooter_Remastered/"
E = "Space_Shooter_Extension/Sprites/"

copies = {
    # ---- ships ----
    SP + "/player_ship.png": S + "playerShip2_blue.png",
    SP + "/player_ship_alt.png": S + "playerShip1_blue.png",
    SP + "/player_ship_alt2.png": S + "playerShip3_blue.png",
    SP + "/player_red.png": S + "playerShip2_red.png",
    SP + "/player_green.png": S + "playerShip2_green.png",
    SP + "/enemy_scout.png": S + "Enemies/enemyBlack1.png",
    SP + "/enemy_fighter.png": S + "Enemies/enemyBlue3.png",
    SP + "/enemy_heavy.png": S + "Enemies/enemyRed1.png",
    SP + "/enemy_darter.png": S + "Enemies/enemyBlack4.png",
    SP + "/ufo_red.png": S + "ufoRed.png",
    SP + "/ufo_blue.png": S + "ufoBlue.png",
    SP + "/ufo_green.png": S + "ufoGreen.png",
    SP + "/ufo_yellow.png": S + "ufoYellow.png",
    SP + "/ext_ship_01.png": E + "Ships/spaceShips_001.png",
    SP + "/ext_ship_02.png": E + "Ships/spaceShips_003.png",
    SP + "/ext_ship_03.png": E + "Ships/spaceShips_005.png",
    SP + "/ext_ship_04.png": E + "Ships/spaceShips_008.png",
    SP + "/ext_ship_05.png": E + "Ships/spaceShips_010.png",
    SP + "/station_01.png": E + "Station/spaceStation_001.png",
    SP + "/station_02.png": E + "Station/spaceStation_006.png",
    SP + "/station_03.png": E + "Station/spaceStation_012.png",
    SP + "/station_04.png": E + "Station/spaceStation_020.png",
    SP + "/astronaut_01.png": E + "Astronauts/spaceAstronauts_001.png",
    SP + "/astronaut_02.png": E + "Astronauts/spaceAstronauts_003.png",
    SP + "/building_01.png": E + "Building/spaceBuilding_001.png",
    SP + "/rocket_01.png": E + "Rockets/spaceRockets_001.png",
    # ---- simple space set (also used) ----
    SP + "/simple_ship.png": "Simple_Space/ship_B.png",
    SP + "/simple_enemy.png": "Simple_Space/enemy_C.png",
    SP + "/simple_station.png": "Simple_Space/station_A.png",
    SP + "/simple_star_large.png": "Simple_Space/star_large.png",
    SP + "/simple_star_small.png": "Simple_Space/star_tiny.png",
    SP + "/simple_icon_plus.png": "Simple_Space/icon_plusLarge.png",
    SP + "/simple_icon_cross.png": "Simple_Space/icon_crossLarge.png",
    SP + "/simple_effect_purple.png": "Simple_Space/effect_purple.png",
    SP + "/simple_meteor.png": "Simple_Space/meteor_detailedLarge.png",
    # ---- meteors ----
    SP + "/meteor_big.png": S + "Meteors/meteorBrown_big1.png",
    SP + "/meteor_big_2.png": S + "Meteors/meteorGrey_big2.png",
    SP + "/meteor_med.png": S + "Meteors/meteorGrey_med1.png",
    SP + "/meteor_small.png": S + "Meteors/meteorBrown_small1.png",
    SP + "/meteor_tiny.png": S + "Meteors/meteorGrey_tiny1.png",
    SP + "/ext_meteor_01.png": E + "Meteors/spaceMeteors_001.png",
    SP + "/ext_meteor_02.png": E + "Meteors/spaceMeteors_003.png",
    # ---- lasers / missiles ----
    SP + "/laser_player.png": S + "Lasers/laserBlue01.png",
    SP + "/laser_player_alt.png": S + "Lasers/laserBlue09.png",
    SP + "/laser_enemy.png": S + "Lasers/laserRed01.png",
    SP + "/laser_enemy_alt.png": S + "Lasers/laserRed07.png",
    SP + "/laser_green.png": S + "Lasers/laserGreen01.png",
    SP + "/missile_enemy.png": E + "Missiles/spaceMissiles_001.png",
    SP + "/missile_enemy_2.png": E + "Missiles/spaceMissiles_004.png",
    SP + "/missile_player.png": E + "Missiles/spaceMissiles_016.png",
    # ---- power ups ----
    SP + "/pu_shield.png": S + "Power-ups/powerupBlue_shield.png",
    SP + "/pu_rapid.png": S + "Power-ups/powerupGreen_bolt.png",
    SP + "/pu_triple.png": S + "Power-ups/powerupYellow_star.png",
    SP + "/pu_life.png": S + "Power-ups/powerupRed_star.png",
    SP + "/pu_blue.png": S + "Power-ups/powerupBlue.png",
    SP + "/pu_green.png": S + "Power-ups/powerupGreen.png",
    SP + "/pu_yellow.png": S + "Power-ups/powerupYellow.png",
    SP + "/pu_red.png": S + "Power-ups/powerupRed.png",
    SP + "/badge_bolt.png": S + "Power-ups/bolt_gold.png",
    SP + "/badge_shield.png": S + "Power-ups/shield_gold.png",
    SP + "/badge_star.png": S + "Power-ups/star_gold.png",
    # ---- fx ----
    SP + "/shield_ring.png": S + "Effects/shield1.png",
    SP + "/fx_speed.png": S + "Effects/speed.png",
    SP + "/fx_star1.png": S + "Effects/star1.png",
    SP + "/fx_star2.png": S + "Effects/star2.png",
    SP + "/engine_fire.png": S + "Effects/fire00.png",
    SP + "/engine_small.png": S + "Parts/engine1.png",
    SP + "/engine_big.png": S + "Parts/engine4.png",
    # ---- backgrounds ----
    SP + "/bg_blue.png": S + "Backgrounds/blue.png",
    SP + "/bg_purple.png": S + "Backgrounds/purple.png",
    SP + "/bg_dark.png": S + "Backgrounds/darkPurple.png",
    SP + "/bg_black.png": S + "Backgrounds/black.png",
    # ---- ui sprites from shooter pack ----
    UI + "/life.png": S + "UI/playerLife1_blue.png",
    UI + "/life_red.png": S + "UI/playerLife1_red.png",
    UI + "/icon_life.png": S + "UI/playerLife2_blue.png",
    UI + "/crosshair.png": "UIPackSciFi/crossair_red.png",
}

# numbered frames
for i in range(9):
    copies[f"{SP}/explosion/reg_{i}.png"] = f"Explosion_Pack/Regular_explosion/regularExplosion0{i}.png"
    copies[f"{SP}/explosion/simple_{i}.png"] = f"Explosion_Pack/Simple_explosion/simpleExplosion0{i}.png"
    copies[f"{SP}/smoke/expl_{i}.png"] = f"Smoke_Particles/Explosion/explosion0{i}.png"
for i in range(10):
    copies[f"{SP}/planets/planet_{i}.png"] = f"Planets/Planets/planet0{i}.png"
for i in range(20):
    copies[f"{SP}/flame/fire_{i:02d}.png"] = f"{S}Effects/fire{i:02d}.png"
for i in range(25):
    copies[f"{SP}/puff/puff_{i:02d}.png"] = f"Smoke_Particles/White_puff/whitePuff{i:02d}.png"

# particles (transparent PNG pack)
for name in ["star_01", "star_02", "star_03", "star_04", "circle_01", "circle_02", "spark_01",
             "spark_03", "smoke_05", "light_01", "muzzle_02", "flare_01", "trace_01", "trace_03"]:
    copies[f"{SP}/particles/{name}.png"] = f"Particle_Pack/PNG_(Transparent)/{name}.png"

# ---- UI pack (sci-fi) ----
scifi = "UIPackSciFi/"
for name in ["glassPanel", "glassPanel_corners", "glassPanel_cornerTL", "glassPanel_cornerTR",
             "glassPanel_cornerBL", "glassPanel_cornerBR", "glassPanel_projection", "glassPanel_tab",
             "metalPanel", "metalPanel_blue", "metalPanel_green", "metalPanel_red", "metalPanel_yellow",
             "metalPanel_blueCorner", "metalPanel_greenCorner", "metalPanel_redCorner",
             "metalPanel_yellowCorner", "metalPanel_plate", "squareBlue", "squareGreen", "squareRed",
             "squareWhite", "squareYellow", "dotBlue", "dotGreen", "dotRed", "dotWhite", "dotYellow",
             "crossair_white", "crossair_red", "cursor_pointer3D", "cursor_pointerFlat"]:
    copies[f"{UI}/{name}.png"] = scifi + name + ".png"

for color in ["blue", "green", "red", "white", "yellow", "shadow"]:
    for part in ["left", "mid", "right"]:
        copies[f"{UI}/bar_{color}_{part}.png"] = f"{scifi}barHorizontal_{color}_{part}.png"
for color in ["Blue", "Green", "Red", "Grey", "Yellow"]:
    for name in ["button_rectangle", "button_rectangle_depth", "button_square", "button_square_depth"]:
        src = f"{scifi}{color}/{name}.png"
        if os.path.exists(os.path.join(K, src)):
            copies[f"{UI}/btn_{color.lower()}_{name.replace('button_', '')}.png"] = src

# classic UI pack buttons + icons
for name in ["button_rectangle_depth_gloss", "button_rectangle_gloss", "button_square_depth_gloss",
             "button_round_depth_gloss", "button_rectangle_depth_gradient"]:
    copies[f"{UI}/classic_{name}.png"] = f"UIPack/Blue/{name}.png"
for name in ["icon_play_light", "icon_play_dark", "icon_repeat_light", "icon_arrow_down_light",
             "icon_arrow_up_light", "icon_pause_light", "icon_cross_light", "icon_home_light",
             "icon_sound_on_light", "icon_sound_off_light", "icon_checkmark_light"]:
    src = f"UIPack/Extra/{name}.png"
    if os.path.exists(os.path.join(K, src)):
        copies[f"{UI}/{name}.png"] = src
# cursors
for name in ["cursor_hand", "cursor_pointer3D"]:
    copies[f"{UI}/{name}_scifi.png"] = scifi + name + ".png"

# ---- audio ----
A = "audio/kenney/"
copies.update({
    SFX + "/shoot_player.ogg": A + "sfx/laser_small_000.ogg",
    SFX + "/shoot_player_2.ogg": A + "sfx/laser_small_002.ogg",
    SFX + "/shoot_player_big.ogg": A + "sfx/laser_large_000.ogg",
    SFX + "/shoot_enemy.ogg": A + "sfx/laser_retro_000.ogg",
    SFX + "/shoot_enemy_2.ogg": A + "sfx/laser_retro_002.ogg",
    SFX + "/explosion_big.ogg": A + "sfx/explosion_crunch_002.ogg",
    SFX + "/explosion_big_2.ogg": A + "sfx/explosion_crunch_004.ogg",
    SFX + "/explosion_small.ogg": A + "sfx/explosion_crunch_000.ogg",
    SFX + "/explosion_low.ogg": A + "sfx/low_frequency_explosion_000.ogg",
    SFX + "/hit_metal.ogg": A + "sfx/impact_metal_000.ogg",
    SFX + "/hit_metal_2.ogg": A + "sfx/impact_metal_002.ogg",
    SFX + "/pickup.ogg": A + "ui/confirmation_001.wav",
    SFX + "/shield_on.ogg": A + "sfx/force_field_000.ogg",
    SFX + "/shield_hit.ogg": A + "sfx/force_field_001.ogg",
    SFX + "/engine.ogg": A + "sfx/space_engine_small_001.ogg",
    SFX + "/warp.ogg": A + "sfx/thruster_fire_000.ogg",
    SFX + "/ui_click.wav": A + "ui/click_002.wav",
    SFX + "/ui_select.wav": A + "ui/select_007.wav",
    SFX + "/ui_tick.wav": A + "ui/tick_002.wav",
    SFX + "/ui_confirm.wav": A + "ui/confirmation_001.wav",
    SFX + "/ui_error.wav": A + "ui/error_004.wav",
    SFX + "/ui_switch.wav": A + "ui/switch_003.wav",
    SFX + "/music_menu.ogg": A + "music/jingles_nes_0.ogg",
    SFX + "/music_game.ogg": A + "music/jingles_steel_2.ogg",
    SFX + "/music_gameover.ogg": A + "music/jingles_hit_0.ogg",
    SFX + "/music_start.ogg": A + "music/jingles_hit_15.ogg",
    SFX + "/music_bonus.ogg": A + "music/jingles_pizzi_1.ogg",
})

missing = []
count = 0
for dst, src in copies.items():
    s = os.path.join(ROOT if src.startswith(("audio/", "fonts/")) else K, src)
    if not os.path.exists(s):
        missing.append(src)
        continue
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copy2(s, dst)
    count += 1

print("copied", count, "missing", len(missing))
for m in missing:
    print("MISSING", m)

manifest = {os.path.relpath(d, ROOT): "kenney/" + s for d, s in sorted(copies.items())}
with open(os.path.join(ROOT, "art", "curated_manifest.json"), "w") as f:
    json.dump(manifest, f, indent=1)
