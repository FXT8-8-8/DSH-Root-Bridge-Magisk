#!/system/bin/sh
# webstatus.sh — Magisk WebUI has no JS exec API. The worker runs this to
# mirror the WebUI read commands into plain files under webroot/.
# Bodies are extracted verbatim from webroot/app.js so both channels agree.
STATE=${DSH_ROOT_STATEDIR:-/data/adb/dsh_root_bridge}
CHAN=$STATE/channel
MODDIR=${DSH_ROOT_MODDIR:-/data/adb/modules/dsh_root_bridge}
BB=${DSH_ROOT_BUSYBOX:-/data/adb/magisk/busybox}
[ -x "$BB" ] || BB=/system/bin/busybox
mode=$1
if [ "$mode" = "--status" ]; then
# Module metadata for Magisk WebUI, which has no ksu.moduleInfo() to read.
mp="$MODDIR/module.prop"
if [ -r "$mp" ]; then
  echo "version=$(sed -n 's/^version=//p' "$mp" 2>/dev/null | head -n 1)"
  echo "version_code=$(sed -n 's/^versionCode=//p' "$mp" 2>/dev/null | head -n 1)"
  echo "name=$(sed -n 's/^name=//p' "$mp" 2>/dev/null | head -n 1)"
  echo "author=$(sed -n 's/^author=//p' "$mp" 2>/dev/null | head -n 1)"
fi
echo "uid=$(id -u)"
echo "ctx=$(cat /proc/self/attr/current 2>/dev/null)"
echo "boot=$(getprop sys.boot_completed 2>/dev/null)"
if [ -x "$BB" ]; then
  "$BB" pgrep -f "$MODDIR/dsh-rootd.sh" >/dev/null 2>&1 && echo "worker=1" || echo "worker=0"
  "$BB" pgrep -f "$MODDIR/watchdog.sh" >/dev/null 2>&1 && echo "supervisor=1" || echo "supervisor=0"
else
  echo "worker=0"
  echo "supervisor=0"
fi
if [ -d "$CHAN/queue" ] && [ -d "$CHAN/queue-chroot" ] && [ -d "$CHAN/running" ] && [ -d "$CHAN/done" ]; then
  echo "ready=1"
else
  echo "ready=0"
fi
Q1=$(ls -1 "$CHAN/queue" 2>/dev/null | wc -l)
Q2=$(ls -1 "$CHAN/queue-chroot" 2>/dev/null | wc -l)
echo "queue=$((Q1 + Q2))"
echo "running=$(ls -1 "$CHAN/running" 2>/dev/null | wc -l)"
echo "done=$(ls -1 "$CHAN/done" 2>/dev/null | wc -l)"
RUN_JOB=""
RUN_KIND=""
RUN_MODE=""
RUN_ELAPSED=0
for rj in "$CHAN"/running/*; do
  [ -d "$rj" ] || continue
  [ -L "$rj" ] && continue
  RUN_JOB=\${rj##*/}
  RUN_KIND=$(head -n 1 "$rj/kind" 2>/dev/null)
  case "$RUN_KIND" in shell|txn|chroot) ;; *) RUN_KIND=unknown ;; esac
  RUN_MODE=$(head -n 1 "$rj/mode" 2>/dev/null)
  case "$RUN_MODE" in app|root) ;; *) RUN_MODE="" ;; esac
  RUN_START=$(head -n 1 "$rj/started" 2>/dev/null)
  NOW_S=$(date +%s)
  case "$RUN_START" in
    ''|*[!0-9]*) RUN_ELAPSED=0 ;;
    *) RUN_ELAPSED=$((NOW_S - RUN_START)); [ "$RUN_ELAPSED" -ge 0 ] || RUN_ELAPSED=0 ;;
  esac
  break
done
echo "run_job=$RUN_JOB"
echo "run_kind=$RUN_KIND"
echo "run_mode=$RUN_MODE"
echo "run_elapsed=$RUN_ELAPSED"
T=$(cat "$CHAN/timeout" 2>/dev/null)
[ -n "$T" ] || T=300
echo "timeout=$T"
CT=$(cat "$STATE/config/chroot-timeout" 2>/dev/null)
case "$CT" in
  ''|*[!0-9]*) CT="" ;;
esac
if [ -z "$CT" ] || [ "$CT" -lt 1 ] || [ "$CT" -gt 86400 ]; then
  CT=$(cat "$CHAN/chroot-timeout" 2>/dev/null)
fi
case "$CT" in
  ''|*[!0-9]*) CT=3600 ;;
esac
[ "$CT" -ge 1 ] && [ "$CT" -le 86400 ] || CT=3600
echo "chroot_timeout=$CT"
FL=$(cat "$STATE/config/file-limit-kb" 2>/dev/null)
case "$FL" in
  ''|*[!0-9]*) FL=524288 ;;
esac
[ "$FL" -ge 1024 ] && [ "$FL" -le 16777216 ] || FL=524288
echo "file_limit_kb=$FL"
K=$(cat "$STATE/config/txn-keep" 2>/dev/null)
case "$K" in
  ''|*[!0-9]*) K=20 ;;
esac
[ "$K" -ge 1 ] && [ "$K" -le 500 ] || K=20
echo "keep=$K"
DK=$(cat "$STATE/config/done-keep" 2>/dev/null)
case "$DK" in
  ''|*[!0-9]*) DK=100 ;;
esac
[ "$DK" -ge 20 ] && [ "$DK" -le 2000 ] || DK=100
echo "done_keep=$DK"
DM=$(cat "$STATE/config/done-max-mb" 2>/dev/null)
case "$DM" in
  ''|*[!0-9]*) DM=200 ;;
esac
[ "$DM" -ge 20 ] && [ "$DM" -le 2000 ] || DM=200
echo "done_max_mb=$DM"
L=0
[ -f "$STATE/config/error-log" ] && [ "$(cat "$STATE/config/error-log" 2>/dev/null)" = "1" ] && L=1
echo "errlog=$L"
A=1
[ -f "$STATE/config/accel" ] && [ "$(cat "$STATE/config/accel" 2>/dev/null)" = "0" ] && A=0
echo "accel=$A"
C=0
[ -f "$CHAN/chroot-ready" ] && C=1
echo "chroot=$C"
CR=0
[ -f "$CHAN/chroot-root-ready" ] && CR=1
echo "chroot_root=$CR"
CAE=""
[ -f "$STATE/chroot-probe-app.reason" ] && CAE=$(head -n 1 "$STATE/chroot-probe-app.reason" 2>/dev/null)
echo "chroot_app_err=$CAE"
CRE=""
[ -f "$STATE/chroot-probe-root.reason" ] && CRE=$(head -n 1 "$STATE/chroot-probe-root.reason" 2>/dev/null)
echo "chroot_root_err=$CRE"
OV=0
[ -f "$STATE/overlay/manifest" ] && OV=$(wc -l < "$STATE/overlay/manifest" 2>/dev/null)
echo "overlay=$OV"
P=0
[ -f "$STATE/overlay/pending" ] && P=1
echo "pending=$P"
BG_HITS=0
if [ -f "$STATE/overlay/boot-guard.count" ]; then
  BG_HITS=$(cat "$STATE/overlay/boot-guard.count" 2>/dev/null)
  case "$BG_HITS" in ''|*[!0-9]*) BG_HITS=0 ;; esac
else
  for bgf in "$STATE"/overlay/manifest.disabled.*; do
    [ -f "$bgf" ] || continue
    BG_HITS=$((BG_HITS + 1))
  done
fi
BG_LAST=0
BG_REASON=unknown
BG_LAST_COUNT=0
if [ -f "$STATE/overlay/last-guard" ]; then
  read -r BG_LAST BG_REASON BG_LAST_COUNT < "$STATE/overlay/last-guard" 2>/dev/null
else
  for bgf in "$STATE"/overlay/manifest.disabled.*; do
    [ -f "$bgf" ] || continue
    BG_LAST=\${bgf##*manifest.disabled.}
    BG_LAST_COUNT=$(grep -c . "$bgf" 2>/dev/null)
  done
fi
case "$BG_LAST" in ''|*[!0-9]*) BG_LAST=0 ;; esac
case "$BG_LAST_COUNT" in ''|*[!0-9]*) BG_LAST_COUNT=0 ;; esac
case "$BG_REASON" in timeout|interrupted) ;; *) BG_REASON=unknown ;; esac
echo "boot_guard_hits=$BG_HITS"
echo "boot_guard_last=$BG_LAST"
echo "boot_guard_reason=$BG_REASON"
echo "boot_guard_last_count=$BG_LAST_COUNT"
LS=0
[ -f "$STATE/error.log" ] && LS=$(wc -c < "$STATE/error.log" 2>/dev/null)
echo "logsize=$LS"
WS=0
[ -f "$STATE/worker.log" ] && WS=$(wc -c < "$STATE/worker.log" 2>/dev/null)
echo "workerlogsize=$WS"
WLK=$(cat "$STATE/config/worker-log-kb" 2>/dev/null)
case "$WLK" in ''|*[!0-9]*) WLK=1024 ;; esac
[ "$WLK" -ge 64 ] && [ "$WLK" -le 16384 ] || WLK=1024
echo "worker_log_kb=$WLK"
SS=0
[ -f "$STATE/service.log" ] && SS=$(wc -c < "$STATE/service.log" 2>/dev/null)
echo "servicelogsize=$SS"
AM=$(cat "$STATE/config/audit-max-kb" 2>/dev/null)
case "$AM" in
  ''|*[!0-9]*) AM=1024 ;;
esac
[ "$AM" -ge 64 ] && [ "$AM" -le 16384 ] || AM=1024
echo "audit_max_kb=$AM"
AR=$(cat "$STATE/config/audit-rotations" 2>/dev/null)
case "$AR" in
  ''|*[!0-9]*) AR=3 ;;
esac
[ "$AR" -ge 1 ] && [ "$AR" -le 10 ] || AR=3
echo "audit_rotations=$AR"
AF=0
[ -f "$STATE/config/audit-full-cmd" ] && [ "$(cat "$STATE/config/audit-full-cmd" 2>/dev/null)" = "1" ] && AF=1
echo "audit_full=$AF"
AC=0
[ -f "$STATE/config/audit-chain" ] && [ "$(cat "$STATE/config/audit-chain" 2>/dev/null)" = "1" ] && AC=1
echo "audit_chain=$AC"
WMODE=""
WINT=60
if [ -f "$STATE/worker.state" ]; then
  while IFS='=' read -r WK WV; do
    case "$WK" in
      mode) WMODE="$WV" ;;
      interval) WINT="$WV" ;;
    esac
  done < "$STATE/worker.state"
fi
case "$WINT" in ''|*[!0-9]*) WINT=60 ;; esac
echo "wake_mode=$WMODE"
echo "maint_interval=$WINT"
MAINT_AGE=""
if [ -f "$STATE/worker.maint" ]; then
  MM=$(stat -c %Y "$STATE/worker.maint" 2>/dev/null)
  NOWM=$(date +%s)
  case "$MM" in
    ''|*[!0-9]*) ;;
    *)
      MAINT_AGE=$((NOWM - MM))
      [ "$MAINT_AGE" -ge 0 ] || MAINT_AGE=0
      ;;
  esac
fi
echo "maint_age=$MAINT_AGE"
SEC_OK=""
SEC_ISSUES=""
if [ -f "$STATE/security.state" ]; then
  while IFS='=' read -r SK SV; do
    case "$SK" in
      ok) SEC_OK="$SV" ;;
      issues) SEC_ISSUES="$SV" ;;
    esac
  done < "$STATE/security.state"
fi
echo "security_ok=$SEC_OK"
echo "security_issues=$SEC_ISSUES"
AS=0
AUDIT_FILES=0
for af in "$STATE/audit.log" "$STATE"/audit.log.*; do
  [ -f "$af" ] || continue
  case "\${af##*/}" in
    audit.log|audit.log.[0-9]|audit.log.[0-9][0-9]) ;;
    *) continue ;;
  esac
  AUDIT_FILES=$((AUDIT_FILES + 1))
  ASZ=$(wc -c < "$af" 2>/dev/null)
  case "$ASZ" in
    ''|*[!0-9]*) ;;
    *) AS=$((AS + ASZ)) ;;
  esac
done
echo "audit_size=$AS"
echo "audit_files=$AUDIT_FILES"
fi

if [ "$mode" = "--overlay" ]; then
(
OV="$STATE/overlay"
P=0
[ -f "$OV/pending" ] && P=1
echo "PENDING=$P"
if [ -f "$OV/manifest" ]; then
  while IFS= read -r target; do
    [ -n "$target" ] || continue
    case "$target" in
      /*) ;;
      *) continue ;;
    esac
    src="$OV/files$target"
    size=0
    [ -f "$src" ] && size=$(stat -c %s "$src" 2>/dev/null)
    case "$size" in ''|*[!0-9]*) size=0 ;; esac
    printf 'O\\t%s\\t%s\\n' "$size" "$target"
  done < "$OV/manifest"
fi
exit 0
)
fi

if [ "$mode" = "--bootguard" ]; then
(
OV="$STATE/overlay"
if [ -f "$OV/boot-guard.history" ]; then
  tail -n 20 "$OV/boot-guard.history" 2>/dev/null | while IFS=' ' read -r ep reason count; do
    [ -n "$ep" ] || continue
    printf 'H\\t%s\\t%s\\t%s\\n' "$ep" "$reason" "$count"
  done
elif [ -f "$OV/last-guard" ]; then
  read -r ep reason count < "$OV/last-guard" 2>/dev/null
  [ -n "$ep" ] && printf 'H\\t%s\\t%s\\t%s\\n' "$ep" "$reason" "$count"
fi
for f in "$OV"/manifest.disabled.*; do
  [ -f "$f" ] || continue
  ep=\${f##*manifest.disabled.}
  case "$ep" in ''|*[!0-9]*) continue ;; esac
  count=$(grep -c . "$f" 2>/dev/null)
  case "$count" in ''|*[!0-9]*) count=0 ;; esac
  printf 'M\\t%s\\t%s\\n' "$ep" "$count"
  n=0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    printf 'T\\t%s\\t%s\\n' "$ep" "$line"
    n=$((n + 1))
    [ "$n" -lt 100 ] || break
  done < "$f"
done
exit 0
)
fi

if [ "$mode" = "--txn" ]; then
(
TXROOT="$STATE/transactions"
TOTAL=0
[ -d "$TXROOT" ] && TOTAL=$(ls -1 "$TXROOT" 2>/dev/null | wc -l)
echo "TOTAL=$TOTAL"
if [ -d "$TXROOT" ]; then
  n=0
  ls -1t "$TXROOT" 2>/dev/null | while IFS= read -r tid; do
    case "$tid" in ''|*[!A-Za-z0-9._-]*) continue ;; esac
    d="$TXROOT/$tid"
    [ -d "$d" ] || continue
    [ -L "$d" ] && continue
    status=$(head -n 1 "$d/status" 2>/dev/null)
    op=$(head -n 1 "$d/op" 2>/dev/null)
    target=$(head -n 1 "$d/target" 2>/dev/null)
    time=$(head -n 1 "$d/time" 2>/dev/null)
    [ -n "$status" ] || status=unknown
    [ -n "$op" ] || op=unknown
    printf 'T\\t%s\\t%s\\t%s\\t%s\\t%s\\n' "$tid" "$status" "$op" "$time" "$target"
    n=$((n+1))
    if [ "$n" -ge 5 ]; then break; fi
  done
fi
exit 0
)
fi

if [ "$mode" = "--donestats" ]; then
(
if [ ! -f "$MODDIR/bin/dsh-done-clean" ]; then
  echo 'ERROR=missing-helper'
  exit 1
fi
DSH_ROOT_STATEDIR="$STATE" sh "$MODDIR/bin/dsh-done-clean" --stats "$CHAN"
)
fi

if [ "$mode" = "--log" ]; then
  [ -f "$STATE/error.log" ] && tail -c 8192 "$STATE/error.log" 2>/dev/null
fi

if [ "$mode" = "--audit" ]; then
  {
    for i in 10 9 8 7 6 5 4 3 2 1; do
      [ -f "$STATE/audit.log.$i" ] || continue
      tail -c 65536 "$STATE/audit.log.$i" 2>/dev/null
      printf '\n'
    done
    [ -f "$STATE/audit.log" ] && tail -c 65536 "$STATE/audit.log" 2>/dev/null
  } | tail -c 65536
fi
