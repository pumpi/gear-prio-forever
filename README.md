# GearPrio

A World of Warcraft: Forever addon that finds the best gear you already own for the stat priority you choose.

Put your stats in order, for example `Spell Power > Intellect > Spirit`. GearPrio checks your equipped gear, bags and bank, shows which combinations are possible and equips the one you pick.

> The interface is currently German only. English is planned, see [Roadmap](#roadmap).

## Features

- **Your own priority:** up to 14 stats in any order, saved per character.
- **Several combinations side by side:** strictly by order, balanced, or maxed for one of your top stats, each compared with what you are wearing.
- **Bank support:** items in the bank are marked with their tab. At the bank, GearPrio offers to fetch and equip them.
- **Stat caps:** hit, expertise and defense stop counting at their raid boss cap. Talents are taken into account, and every cap can be changed or turned off.
- **Set bonuses:** bonuses with a fixed stat value are included. Procs and conditional bonuses are listed but not counted.
- **Stat conversions:** class rules and talents are included, such as Strength to Attack Power or the hunter talent Careful Aim.
- **Item locks:** click an equipped item to keep it, for example a trinket with a strong effect.
- **Equipment Manager:** saves a combination as a regular WoW equipment set.
- **Import:** reads Pawn strings and simple lists, with a preview before anything changes.
- **Wowhead links:** shows the address of the stat guide for your spec, ready to copy.

## Installation

1. Download the latest `GearPrio-vX.Y.Z-forever.zip` from the Releases page (not "Code > Download ZIP").
2. Copy the `GearPrio` folder to `World of Warcraft\_forever_\Interface\AddOns`.
3. Restart the game.

The path must end in `AddOns\GearPrio\GearPrio.toc`.

## Usage

1. Open the window with `/gearprio`, `/gprio` or the minimap button.
2. Add your stats, most important first, or import a list.
3. Visit your bank once so GearPrio can read it. It remembers the contents afterwards.
4. Pick a combination and click **Anlegen** (equip) or **Als Set speichern** (save as set).

WoW can only save gear you are wearing, so saving a set equips it first.

## Import formats

Click **Importieren** and paste one of these:

**Pawn string**, sorted by weight:

```
( Pawn: v1: "My Weights": Class=Druid, Agility=1.0, Strength=0.9, CritRating=0.77 )
```

**Simple list**, in English or German:

```
Hit > Crit > Haste > Agility
```

Commas, numbered lists and one stat per line also work. Only the order is imported, not the weights. Unknown words are skipped and shown in the preview.

## Limitations

- Procs, on-use effects and weapon skill are not part of the calculation.
- Set bonuses are recognized on German and English clients only.
- Active buffs count toward your caps, so check caps without buffs.
- With many items and several caps at once, the result is very good but not guaranteed to be the absolute best.
- GearPrio does not calculate or equip anything during combat.

## Roadmap

- **1.2.0:** export to WoWSims
- **1.3.0:** more languages, starting with English

## Feedback

Found a bug or a set bonus that is not recognized? Please open an issue with your class, client language and the exact text or error message. `/console scriptErrors 1` makes WoW show Lua errors.

---

GearPrio is a fan project and is not affiliated with Blizzard Entertainment, Wowhead, Pawn or WoWSims.