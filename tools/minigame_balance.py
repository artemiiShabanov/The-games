#!/usr/bin/env python3
"""Scenarios for the fifteen release games. Run directly for a reproducible sensitivity check."""
import argparse
from collections import Counter
import json
import math
import random
import statistics
import re
from pathlib import Path

# Expected score in a familiar task at t=.60. Three concrete play traces per
# task are specified in docs/specs/minigame_balance_validation.md.
# Last weight estimates how much execution vs. planning changes the trace.
SCENARIOS = {
    "profiler_workbench": ((.33, .70, .95), .55),
    "audio_workbench": ((.40, .72, .94), .80),
    "arm_workbench": ((.19, .60, .95), .20),
    "graphics_workbench": ((.45, .77, .96), .15),
    "balance_workbench": ((.46, .76, .99), .05),
    "runner": ((.40, .70, .90), .90),
    "rings": ((.31, .64, .90), .55),
    "pairs": ((.35, .67, .92), .10),
    "stack": ((.41, .71, .92), .95),
    "doorway": ((.33, .67, .83), .65),
    "inflate": ((.40, .60, .80), .90),
    "mole": ((.41, .69, .92), .95),
    "putt": ((.56, .80, .95), .55),
    "puzzle_cut": ((.44, .72, .90), .10),
    "walk_rig": ((.39, .74, .96), .95),
}
# Aspect order is the staff role index in the game.
ASPECTS = ("profiler_workbench", "audio_workbench", "arm_workbench",
           "graphics_workbench", "balance_workbench")
ARCADES = tuple(key for key in SCENARIOS if key not in ASPECTS)
PROFILES = ("weak", "mid", "strong")


def score_to_risk(score, points, mult):
    """Same five evenly spaced linear knots as SprintTuning.bug_chance."""
    pos = min(max(score, 0), 1) * 4
    i = min(int(pos), 3)
    return (points[i] + (pos - i) * (points[i + 1] - points[i])) * mult


def release_plan(rng):
    tasks = list(ASPECTS)
    rng.shuffle(tasks)
    manual, final = rng.sample(ARCADES, 2)
    tasks.insert(rng.randrange(3), manual)
    tasks.append(final)
    return tasks


def sample_score(game, execution, planning, difficulty_loss, rng):
    scores, motor_weight = SCENARIOS[game]
    target = scores[execution] * motor_weight + scores[planning] * (1 - motor_weight)
    # Triangular, symmetric round-to-round variation, before clamping to attainable scores.
    return min(1., max(0., target - difficulty_loss + .18 * (rng.random() - rng.random())))


def check_roster(path):
    def active_ids(resources, arcades):
        ids = set()
        for resource in resources:
            data = resource.read_text(encoding="utf-8").split("[resource]")[-1]
            if arcades and not re.search(r"^kind = [12]$", data, re.MULTILINE):
                continue
            if re.search(r"^scene = ExtResource", data, re.MULTILINE):
                ids.add(re.search(r'^id = &"([^"]+)"', data, re.MULTILINE).group(1))
        return ids

    assert active_ids((path / "workbenches").glob("*.tres"), False) == set(ASPECTS)
    assert active_ids(path.glob("*.tres"), True) - {"lights_out", "mash"} == set(ARCADES)


def observed(path, version):
    """Output aggregates only. Never pool bots, or silently mix scoring versions."""
    rows = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.strip():
            r = json.loads(line)
            if (r.get("bot") is False and r.get("minigame") in SCENARIOS
                    and r.get("balance_version", 1) == version):
                rows.append(r)
    print(f"balance_version={version}, observations={len(rows)}, sessions={len({r['session'] for r in rows})}, "
          f"contexts={dict(Counter(r['context'] for r in rows))}")
    for game in SCENARIOS:
        sample = [r for r in rows if r["minigame"] == game]
        if sample:
            print(f"{game:22} n={len(sample):3} timeouts={sum(r['timed_out'] for r in sample):3}"
                  f" median={statistics.median(r['score'] for r in sample):.2f}")
        else:
            print(f"{game:22} n=  0")


def report(samples, seed):
    import player_sim as sim

    check_roster(sim.RES / "minigames")
    params = sim.base_params()
    points = params["sprints"]["bug_risk_by_quarter"]
    for index, value in enumerate(points):
        assert 0 < value < 1 and math.isclose(score_to_risk(index / 4, points, 1), value)
        assert index == 0 or value < points[index - 1]
    print("Fixed-stage trials: all tasks previously seen, no staff; seven bug rolls before fixes.")
    scenarios = [("weak", "weak"), ("mid", "mid"), ("strong", "strong"),
                 ("weak", "strong"), ("strong", "weak")]
    for motor, plan in scenarios:
        print(f"motor={motor} plan={plan}")
        for progress in (0., .5, 1.):
            for tech in (0, 2, 4):
                # Matched seeds for all profiles and technologies for paired comparison.
                rng = random.Random(seed)
                run = sim.Run(params, {**sim.HANDS[motor], "planning": plan}, "none", rng)
                run.cap = 11
                run.release = round(10 * progress) + 1
                counts = []
                for _ in range(samples):
                    run.seen_tasks = set(SCENARIOS)
                    counts.append(run.develop(tech)[1])
                mean = statistics.mean(counts)
                half_width = 1.96 * statistics.stdev(counts) / samples ** .5
                print(f"  release={run.release:2} tech={tech} bugs={mean:.3f} ±{half_width:.3f}")


def staff_trial(samples, seed, scale):
    """Compare hiring policies using a fresh identical starting seed for each paired career."""
    import player_sim as sim

    params = sim.base_params()
    effects = params["staff"]["effect"]
    for i in range(len(ASPECTS) * len(sim.GRADES)):
        effects[i] = min(1., effects[i] * scale)
    for hands in PROFILES:
        rates = []
        endings = {}
        for hire in sim.HIRES:
            endings[hire] = [
                sim.Run(params, sim.HANDS[hands], hire, random.Random(seed * 1000 + i)).play()["ending"]
                for i in range(samples)
            ]
            if hire != "none":
                target = ("legend", "corporation") if hands == "strong" else ("bankruptcy",)
                rates.append(sum(x in target for x in endings[hire]) / samples)
        print(f"scale={scale} hands={hands} staffed target-ending rate={statistics.mean(rates):.3f}")
        if hands == "mid":
            diffs = [int(a == "bankruptcy") - int(b == "bankruptcy")
                     for a, b in zip(endings["none"], endings["useful"])]
            half_width = 1.96 * statistics.stdev(diffs) / math.sqrt(samples)
            print(f"  no hire minus prudent hire bankruptcy: {statistics.mean(diffs):.3f} ±{half_width:.3f}")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--samples", type=int, default=4000)
    cli.add_argument("--seed", type=int, default=17)
    cli.add_argument("--stats", type=Path, help="print anonymized local telemetry aggregates instead")
    cli.add_argument("--version", type=int, default=2, help="telemetry balance_version (old logs: 1)")
    cli.add_argument("--staff-effect", type=float, help="paired careers with scaled specialist effects")
    args = cli.parse_args()
    if args.samples < 2:
        cli.error("--samples must be >= 2")
    if args.stats:
        observed(args.stats, args.version)
    elif args.staff_effect is not None:
        staff_trial(args.samples, args.seed, args.staff_effect)
    else:
        report(args.samples, args.seed)
