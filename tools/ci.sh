#!/bin/sh
# Проверки The Games одним прогоном (#39): модель экономики против тюнинга и автотесты систем
# без окна. Зелёный, когда все шаги зелёные; код выхода 1 при первом красном шаге не
# прерывает остальные, итог в конце.
#   sh tools/ci.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 1
status=0
step() {
  name=$1; shift
  if "$@" > /tmp/thegames_ci.log 2>&1; then
    echo "ok   $name"
  else
    echo "FAIL $name"; tail -20 /tmp/thegames_ci.log; status=1
  fi
}
step "model_run --check" python3 tools/model_run.py --check
step "player_sim --check" python3 tools/player_sim.py --check
step "settings check" python3 tools/check_settings.py --check
step "i18n check" python3 tools/i18n.py --check
export HEADLESS=1
step "economy_test" sh tools/autotest.sh --scene=economy_test --frames=200
step "success_test" sh tools/autotest.sh --scene=success_test --frames=200
step "constructor_test" sh tools/autotest.sh --scene=constructor_test --frames=400
step "sounds_test" sh tools/autotest.sh --scene=sounds_test --frames=30
step "mouse_test" sh tools/autotest.sh --scene=mouse_test --frames=1500
step "feed_test" sh tools/autotest.sh --scene=feed_test --frames=400
step "event_test" sh tools/autotest.sh --scene=event_test --frames=600
step "profile_test" sh tools/autotest.sh --scene=profile_test --frames=30
step "gallery_test" sh tools/autotest.sh --scene=gallery_test --time-scale=4 --frames=2500
step "hub_test" sh tools/autotest.sh --scene=hub_test --frames=60
step "options_test" sh tools/autotest.sh --scene=options_test --frames=30
step "cover_test" sh tools/autotest.sh --scene=cover_test --frames=60
step "studio_test" sh tools/autotest.sh --scene=studio_test --frames=600
step "studio_backdrop_test" sh tools/autotest.sh --scene=studio_backdrop_test --frames=30
step "bugfix_test" sh tools/autotest.sh --scene=bugfix_test --time-scale=4 --frames=3000
step "release bug sources and risk" sh tools/autotest.sh --scene=sprint_plan_test --frames=180
step "workbench partial scores" sh tools/autotest.sh --scene=workbench_scores_test --frames=60
step "arcade partial scores" "${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}" --headless --path thegames -s debug/tools/check_arcade_scores.gd
step "release queue" sh tools/autotest.sh --scene=sprint_runner_test --release-queue --frames=38000
step "sprint plan" sh tools/autotest.sh --scene=sprint_runner_test --time-scale=4 --frames=6500
step "demo bugs" sh tools/autotest.sh --scene=demo_test --bugs --frames=3000
step "minigame mash" sh tools/autotest.sh --scene=sprint_runner_test --minigame=mash --frames=1500
step "minigame stack" sh tools/autotest.sh --scene=sprint_runner_test --minigame=stack --frames=2500
step "minigame doorway" sh tools/autotest.sh --scene=sprint_runner_test --minigame=doorway --frames=3500
step "minigame doorway hard" sh tools/autotest.sh --scene=sprint_runner_test --minigame=doorway --t=1 --frames=3500
step "minigame inflate" sh tools/autotest.sh --scene=sprint_runner_test --minigame=inflate --frames=3500
step "minigame inflate hard" sh tools/autotest.sh --scene=sprint_runner_test --minigame=inflate --t=1 --frames=3500
step "vector sheet" sh tools/autotest.sh --scene=vector_test --frames=90
step "vector probe bugs" sh tools/autotest.sh --scene=vector_test --probe --bugs --frames=2500
step "demo platformer vector" sh tools/autotest.sh --scene=demo_test --tech=vector --frames=5000
step "demo platformer vector bugs" sh tools/autotest.sh --scene=demo_test --tech=vector --bugs --frames=7000
step "feed platformer vector" sh tools/autotest.sh --scene=feed_test --tech=vector --frames=400
step "demo racing vector" sh tools/autotest.sh --scene=demo_test --genre=racing --tech=vector --frames=7000
step "demo racing vector bugs" sh tools/autotest.sh --scene=demo_test --genre=racing --tech=vector --bugs --frames=8000
step "feed racing vector" sh tools/autotest.sh --scene=feed_test --genre=racing --tech=vector --frames=400
step "demo shooter vector" sh tools/autotest.sh --scene=demo_test --genre=shooter --tech=vector --frames=6000
step "demo shooter vector bugs" sh tools/autotest.sh --scene=demo_test --genre=shooter --tech=vector --bugs --frames=9000
step "feed shooter vector" sh tools/autotest.sh --scene=feed_test --genre=shooter --tech=vector --frames=400
step "demo sport vector" sh tools/autotest.sh --scene=demo_test --genre=sport --tech=vector --frames=7000
step "demo sport vector bugs" sh tools/autotest.sh --scene=demo_test --genre=sport --tech=vector --bugs --frames=9000
step "feed sport vector" sh tools/autotest.sh --scene=feed_test --genre=sport --tech=vector --frames=400
step "demo fighting vector" sh tools/autotest.sh --scene=demo_test --genre=fighting --tech=vector --frames=4000
step "demo fighting vector bugs" sh tools/autotest.sh --scene=demo_test --genre=fighting --tech=vector --bugs --frames=5000
step "feed fighting vector" sh tools/autotest.sh --scene=feed_test --genre=fighting --tech=vector --frames=400
step "bit16 sheet" sh tools/autotest.sh --scene=bit16_test --frames=120
step "bit16 probe side bugs" sh tools/autotest.sh --scene=bit16_test --probe=side --bugs --frames=2500
step "bit16 probe depth bugs" sh tools/autotest.sh --scene=bit16_test --probe=depth --bugs --frames=2500
step "demo platformer bit16" sh tools/autotest.sh --scene=demo_test --tech=bit16 --frames=5000
step "demo platformer bit16 bugs" sh tools/autotest.sh --scene=demo_test --tech=bit16 --bugs --frames=7000
step "feed platformer bit16" sh tools/autotest.sh --scene=feed_test --tech=bit16 --frames=400
step "demo racing bit16" sh tools/autotest.sh --scene=demo_test --genre=racing --tech=bit16 --frames=9000
step "demo racing bit16 bugs" sh tools/autotest.sh --scene=demo_test --genre=racing --tech=bit16 --bugs --frames=10000
step "feed racing bit16" sh tools/autotest.sh --scene=feed_test --genre=racing --tech=bit16 --frames=400
step "demo racing" sh tools/autotest.sh --scene=demo_test --genre=racing --frames=9000
step "demo racing bugs" sh tools/autotest.sh --scene=demo_test --genre=racing --bugs --frames=9000
step "feed racing" sh tools/autotest.sh --scene=feed_test --genre=racing --frames=400
step "demo shooter bit16" sh tools/autotest.sh --scene=demo_test --genre=shooter --tech=bit16 --frames=5000
step "demo shooter bit16 bugs" sh tools/autotest.sh --scene=demo_test --genre=shooter --tech=bit16 --bugs --frames=7000
step "feed shooter bit16" sh tools/autotest.sh --scene=feed_test --genre=shooter --tech=bit16 --frames=400
step "demo shooter" sh tools/autotest.sh --scene=demo_test --genre=shooter --frames=6000
step "demo shooter bugs" sh tools/autotest.sh --scene=demo_test --genre=shooter --bugs --frames=9000
step "feed shooter" sh tools/autotest.sh --scene=feed_test --genre=shooter --frames=400
step "demo sport bit16" sh tools/autotest.sh --scene=demo_test --genre=sport --tech=bit16 --frames=9000
step "demo sport bit16 bugs" sh tools/autotest.sh --scene=demo_test --genre=sport --tech=bit16 --bugs --frames=10000
step "feed sport bit16" sh tools/autotest.sh --scene=feed_test --genre=sport --tech=bit16 --frames=400
step "demo sport" sh tools/autotest.sh --scene=demo_test --genre=sport --frames=9000
step "demo sport bugs" sh tools/autotest.sh --scene=demo_test --genre=sport --bugs --frames=18000
step "feed sport" sh tools/autotest.sh --scene=feed_test --genre=sport --frames=400
step "demo fighting bit16" sh tools/autotest.sh --scene=demo_test --genre=fighting --tech=bit16 --frames=10000
step "demo fighting bit16 bugs" sh tools/autotest.sh --scene=demo_test --genre=fighting --tech=bit16 --bugs --frames=19500
step "feed fighting bit16" sh tools/autotest.sh --scene=feed_test --genre=fighting --tech=bit16 --frames=400
step "lowpoly sheet" sh tools/autotest.sh --scene=lowpoly_test --frames=200
step "lowpoly probe behind bugs" sh tools/autotest.sh --scene=lowpoly_test --probe=behind --bugs --frames=5000
step "lowpoly probe first bugs" sh tools/autotest.sh --scene=lowpoly_test --probe=first --bugs --frames=4000
step "look mouse and stick" sh tools/autotest.sh --scene=lowpoly_test --look --frames=600
step "threed sheet" sh tools/autotest.sh --scene=lowpoly_test --tech=threed --frames=700
step "threed probe behind bugs" sh tools/autotest.sh --scene=lowpoly_test --tech=threed --probe=behind --bugs --frames=5000
step "threed probe first bugs" sh tools/autotest.sh --scene=lowpoly_test --tech=threed --probe=first --bugs --frames=4000
step "demo platformer threed" env TIMEOUT=600 sh tools/autotest.sh --scene=demo_test --tech=threed --frames=7000
step "demo platformer threed bugs" env TIMEOUT=600 sh tools/autotest.sh --scene=demo_test --tech=threed --bugs --frames=9000
step "feed platformer threed" sh tools/autotest.sh --scene=feed_test --tech=threed --frames=400
step "demo racing threed" env TIMEOUT=600 sh tools/autotest.sh --scene=demo_test --genre=racing --tech=threed --frames=10500
step "demo racing threed bugs" env TIMEOUT=600 sh tools/autotest.sh --scene=demo_test --genre=racing --tech=threed --bugs --frames=12500
step "feed racing threed" sh tools/autotest.sh --scene=feed_test --genre=racing --tech=threed --frames=400
step "demo shooter threed" env TIMEOUT=600 sh tools/autotest.sh --scene=demo_test --genre=shooter --tech=threed --frames=9000
step "demo shooter threed bugs" env TIMEOUT=600 sh tools/autotest.sh --scene=demo_test --genre=shooter --tech=threed --bugs --frames=11000
step "feed shooter threed" sh tools/autotest.sh --scene=feed_test --genre=shooter --tech=threed --frames=400
step "demo sport threed" env TIMEOUT=600 sh tools/autotest.sh --scene=demo_test --genre=sport --tech=threed --frames=13000
step "demo sport threed bugs" env TIMEOUT=600 sh tools/autotest.sh --scene=demo_test --genre=sport --tech=threed --bugs --frames=16000
step "feed sport threed" sh tools/autotest.sh --scene=feed_test --genre=sport --tech=threed --frames=400
step "demo fighting threed" env TIMEOUT=600 sh tools/autotest.sh --scene=demo_test --genre=fighting --tech=threed --frames=9000
step "demo fighting threed bugs" env TIMEOUT=600 sh tools/autotest.sh --scene=demo_test --genre=fighting --tech=threed --bugs --frames=11000
step "feed fighting threed" sh tools/autotest.sh --scene=feed_test --genre=fighting --tech=threed --frames=400
step "demo platformer lowpoly" sh tools/autotest.sh --scene=demo_test --tech=lowpoly --frames=7000
step "demo platformer lowpoly bugs" sh tools/autotest.sh --scene=demo_test --tech=lowpoly --bugs --frames=9000
step "feed platformer lowpoly" sh tools/autotest.sh --scene=feed_test --tech=lowpoly --frames=400
step "demo racing lowpoly" sh tools/autotest.sh --scene=demo_test --genre=racing --tech=lowpoly --frames=17000
step "demo racing lowpoly bugs" sh tools/autotest.sh --scene=demo_test --genre=racing --tech=lowpoly --bugs --frames=20000
step "feed racing lowpoly" sh tools/autotest.sh --scene=feed_test --genre=racing --tech=lowpoly --frames=400
step "demo shooter lowpoly" sh tools/autotest.sh --scene=demo_test --genre=shooter --tech=lowpoly --frames=6000
step "demo shooter lowpoly bugs" sh tools/autotest.sh --scene=demo_test --genre=shooter --tech=lowpoly --bugs --frames=8000
step "feed shooter lowpoly" sh tools/autotest.sh --scene=feed_test --genre=shooter --tech=lowpoly --frames=400
step "demo sport lowpoly" sh tools/autotest.sh --scene=demo_test --genre=sport --tech=lowpoly --frames=6000
step "demo sport lowpoly bugs" sh tools/autotest.sh --scene=demo_test --genre=sport --tech=lowpoly --bugs --frames=8000
step "feed sport lowpoly" sh tools/autotest.sh --scene=feed_test --genre=sport --tech=lowpoly --frames=400
step "demo fighting lowpoly" sh tools/autotest.sh --scene=demo_test --genre=fighting --tech=lowpoly --frames=7000
step "demo fighting lowpoly bugs" sh tools/autotest.sh --scene=demo_test --genre=fighting --tech=lowpoly --bugs --frames=9000
step "feed fighting lowpoly" sh tools/autotest.sh --scene=feed_test --genre=fighting --tech=lowpoly --frames=400
step "demo fighting" sh tools/autotest.sh --scene=demo_test --genre=fighting --frames=7000
step "demo fighting bugs" sh tools/autotest.sh --scene=demo_test --genre=fighting --bugs --frames=9000
step "feed fighting" sh tools/autotest.sh --scene=feed_test --genre=fighting --frames=400
step "minigame rating" env TIMEOUT=600 sh tools/autotest.sh --scene=minigame_rating_test --time-scale=4 --frames=12000
step "loop M1" sh tools/autotest.sh --loop --time-scale=4 --frames=6500
step "loop M1 en" sh tools/autotest.sh --loop --lang=en --time-scale=4 --frames=6500
step "loop after release" sh tools/autotest.sh --loop --after --time-scale=4 --frames=6500
step "loop remake" sh tools/autotest.sh --loop --remake --releases=3 --time-scale=4 --frames=6500
# Сверка модели (#72): игра на спокойном рынке с руками 0.75 пишет ведомость, модель её пересчитывает.
step "model M2 replay" sh -c 'sh tools/autotest.sh --loop --calm --hands=0.75 --refuse-events --cap=12 --releases=4 --ledger=debug/playtest/ledger_ci.json --time-scale=4 --frames=12000 && python3 tools/model_run.py --replay thegames/debug/playtest/ledger_ci.json'
step "model M3 replay" sh -c 'TIMEOUT=600 sh tools/autotest.sh --loop --calm --hands=0.75 --refuse-events --cap=12 --releases=4 --techs --ledger=debug/playtest/ledger_ci3.json --time-scale=4 --frames=30000 && python3 tools/model_run.py --replay thegames/debug/playtest/ledger_ci3.json'
step "loop remake 2D to 3D" env TIMEOUT=400 sh tools/autotest.sh --loop --remake=lowpoly --start-tech=2 --releases=3 --time-scale=4 --frames=12000
step "loop start threed" env TIMEOUT=400 sh tools/autotest.sh --loop --start-tech=4 --releases=2 --time-scale=4 --frames=14000
step "model M4 replay" sh -c 'TIMEOUT=600 sh tools/autotest.sh --loop --calm --hands=0.75 --refuse-events --cap=12 --releases=3 --start-tech=4 --ledger=debug/playtest/ledger_ci4.json --time-scale=4 --frames=24000 && python3 tools/model_run.py --replay thegames/debug/playtest/ledger_ci4.json'
step "loop rescue" sh tools/autotest.sh --loop --broke-at=2 --releases=3 --time-scale=4 --frames=9000
step "slot save" sh tools/autotest.sh --slot=3 --refuse-events --time-scale=4 --frames=2600
step "slot resume" sh tools/autotest.sh --slot=3 --resume --loop --releases=3 --refuse-events --time-scale=4 --frames=8000
step "menu" sh tools/autotest.sh --menu --frames=60
step "loop refuse rescue" sh tools/autotest.sh --loop --broke-at=2 --refuse-events --releases=3 --time-scale=4 --frames=9000
# Готовые сеттинги кроме пиратов (#135): все 25 демок без единой подмены на пиратский набор.
# Это около сорока минут на сеттинг, поэтому только по просьбе: `SETTINGS_MATRIX=1 sh tools/ci.sh`.
# Полноту по файлам шаг `settings check` выше проверяет всегда.
for n in $([ "${SETTINGS_MATRIX:-0}" = "1" ] && python3 tools/check_settings.py --complete); do
  step "setting $n matrix" sh tools/setting_matrix.sh "$n"
done
[ $status -eq 0 ] && echo "ci: зелёный" || echo "ci: есть красные шаги"
exit $status
