#!/bin/bash
# The depth extra on a scratch Omarchy: on/off, the user's own edits, `git pull --ff-only` (what omarchy update runs) with a
# global pull.rebase=true, updates that are unrelated, near and clashing, and what it refuses. Every case has its own HOME and
# clone and they run in parallel. Nothing outside a scratch folder.
# shellcheck disable=SC2329 # the cases and their helpers are called through run_case
set -u

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT

mkdir -p "$work/bin"
cat >"$work/bin/notify-send" <<'STUB'
#!/bin/bash
echo "$*" >>"$HOME/notified"
STUB
chmod +x "$work/bin/notify-send"

# stands in for quickshell: a tree with BROKEN does not load, nor one where an update's needs-stock meets depth's button. A
# file the probe compiles fails when it says needs-plain while depth's button is there.
cat >"$work/bin/quickshell" <<STUB
#!/bin/bash
echo \$\$ >>"$work/qs.pids"
dir=\$(dirname "\$2")
if grep -rq BROKEN "\$dir" || { grep -rq needs-stock "\$dir" && grep -rq 'button 20 depth' "\$dir"; }; then exit 255; fi
for f in \$(sed -n 's/.*for (const file of \[\(.*\)\]) check.*/\1/p' "\$2" | tr ',"' ' '); do
  if grep -q needs-plain "\$dir/\$f" && grep -q 'button 20 depth' "\$dir/Ui/Button.qml"; then echo "probe-error \$f no longer compiles"; fi
done
echo "INFO: Configuration Loaded"
exec sleep 30
STUB
chmod +x "$work/bin/quickshell"

# A git that dies the way a killed `git apply` leaves things: some files gone, some half written. Every bash script started
# with BASH_ENV=this gets it (a stub on PATH would not reach a hook: git puts its own folder first). With KILL_GROUP=ID the
# whole process group ID dies, as when the terminal of an update is killed: only ever the group of the dying bash, which has
# to be one the test made with setsid (ID is its leader's pid). Anything else is refused, before anything is touched.
cat >"$work/kill.sh" <<'STUB'
git() {
  if [[ " $* " == *" apply "* && " $* " != *--check* && " $* " != *--cached* && " $* " != *--numstat* ]]; then
    if [[ -n ${KILL_GROUP:-} ]] && { ((KILL_GROUP <= 1)) || [[ $(ps -o pgid= $$ | tr -d ' ') != "$KILL_GROUP" ]]; }; then
      echo "kill.sh: not in the test's own process group $KILL_GROUP; not killing" >&2
      exit 97
    fi
    rm -f "$2/shell/Ui/Button.qml"
    if [[ " $* " == *payload/patch* ]]; then
      printf 'half' >"$2/shell/Commons/Style.qml"
      mkdir -p "$2/shell/Ui" && printf 'half' >"$2/shell/Ui/DepthSurface.qml"
    fi
    if [[ -n ${KILL_GROUP:-} ]]; then kill -9 -- "-$KILL_GROUP"; else kill -9 $$; fi
    sleep 5
  fi
  command git "$@"
}
STUB

export GIT_CONFIG_NOSYSTEM=1
identity=(-c user.name=t -c user.email=t@t -c init.defaultBranch=main -c commit.gpgsign=false -c core.hooksPath=/dev/null)
while read -r var; do unset "$var"; done < <(git rev-parse --local-env-vars)

# ---- the fixture: a small Omarchy, and a look whose payload scripts/refresh-patch makes from a changed copy of it
numbered() { seq -f "$1 %g" 1 40; }
build_fixture() {
  local up=$work/upstream proto=$work/proto
  mkdir -p "$up/shell/Ui" "$up/shell/Commons"
  numbered button >"$up/shell/Ui/Button.qml"
  numbered style >"$up/shell/Commons/Style.qml"
  printf 'module qs.Ui\nButton 1.0 Button.qml\n' >"$up/shell/Ui/qmldir"
  echo readme >"$up/shell/README.md"
  numbered other >"$up/other.txt"
  git "${identity[@]}" -C "$up" init -q
  git "${identity[@]}" -C "$up" add -A
  git "${identity[@]}" -C "$up" commit -qm base

  cp -a "$up" "$proto"
  sed -i 's/^button 20$/button 20 depth/' "$proto/shell/Ui/Button.qml"
  sed -i 's/^style 10$/style 10\ndepth style/' "$proto/shell/Commons/Style.qml"
  echo "DepthSurface 1.0 DepthSurface.qml" >>"$proto/shell/Ui/qmldir"
  echo "docs are left out" >>"$proto/shell/README.md"
  mkdir -p "$proto/shell/Ui/shaders"
  echo "surface v1" >"$proto/shell/Ui/DepthSurface.qml"
  echo "shader" >"$proto/shell/Ui/shaders/depth.frag"
  printf 'qsb\0\1\2' >"$proto/shell/Ui/shaders/depth.frag.qsb"
  git "${identity[@]}" -C "$proto" add -A
  git "${identity[@]}" -C "$proto" commit -qm v1
  make_look "$work/look" "$proto" || return 1

  # one that makes the shell fail to load
  cp -a "$proto" "$work/proto-broken"
  sed -i 's/^button 20 depth$/button 20 depth BROKEN/' "$work/proto-broken/shell/Ui/Button.qml"
  git "${identity[@]}" -C "$work/proto-broken" commit -qam broken
  make_look "$work/broken" "$work/proto-broken" || return 1

  # a newer version: another line, a changed new file, one new file gone
  sed -i 's/^button 30$/button 30 depth2/' "$proto/shell/Ui/Button.qml"
  echo "surface v2" >"$proto/shell/Ui/DepthSurface.qml"
  git "${identity[@]}" -C "$proto" rm -qf shell/Ui/shaders/depth.frag
  git "${identity[@]}" -C "$proto" add -A
  git "${identity[@]}" -C "$proto" commit -qm v2
  make_look "$work/look2" "$proto"
}
make_look() { # make_look DIR PROTO
  mkdir -p "$1/scripts" "$1/depth"
  cp "$root/extras" "$root/install.sh" "$root/uninstall.sh" "$1/"
  cp "$root/depth/depth.sh" "$1/depth/"
  cp "$root/scripts/refresh-patch" "$1/scripts/"
  "$1/scripts/refresh-patch" "$2" "$(git -C "$2" rev-list --max-parents=0 HEAD)" >/dev/null
}

# ---- helpers, inside a case
fail() { echo "FAIL $name: $*"; bad=1; }
x() { env -i PATH="$work/bin:/usr/bin" HOME="$h" OMARCHY_PATH="$co" LANG=C.UTF-8 GIT_CONFIG_NOSYSTEM=1 "$@"; }
ex() { x "$look/extras" "$@" >"$h/out" 2>&1; }
must() { ex "$@" || fail "extras $* failed: $(cat "$h/out")"; }
refused() { ex "$@" && fail "extras $* succeeded, it should refuse"; }
killed() { # killed ARGS...: extras ARGS, killed with SIGKILL while git apply is writing
  x env BASH_ENV="$work/kill.sh" "$look/extras" "$@" >"$h/out" 2>&1 && fail "extras $* was not killed: $(cat "$h/out")"
}
no_stash() { snapshot | grep -v 'refs/stash$'; }
same_but_stash() { diff <(echo "$1" | grep -v 'refs/stash$') <(no_stash) >"$h/diff" || fail "checkout differs: $(cat "$h/diff")"; }
says() { grep -q -- "$1" "$h/out" || fail "output lacks '$1': $(cat "$h/out")"; }
is() { # is "depth on ours"
  local got
  got=$(x "$look/extras" status)
  [[ $got == "$1"* ]] || fail "status is '$got', not '$1'"
}
c() { git "${identity[@]}" -C "$co" "$@"; }
up() { # up FILE SED-EXPRESSION: an update lands upstream
  sed -i "$2" "$h/upstream/$1"
  git "${identity[@]}" -C "$h/upstream" add -A
  git "${identity[@]}" -C "$h/upstream" commit -qm update
}
pull() { # what omarchy update runs
  x git -C "$co" pull --ff-only >"$h/pull" 2>&1 || fail "pull failed: $(cat "$h/pull")"
  [[ $(c rev-parse HEAD) == "$(git -C "$h/upstream" rev-parse HEAD)" ]] || fail "pull did not reach upstream's HEAD"
  clean_of_conflicts
}
clean_of_conflicts() {
  grep -rqE '^(<<<<<<<|=======|>>>>>>>)' "$co" --exclude-dir=.git && fail "conflict markers: $(cat "$h/pull")"
  [[ -z $(c ls-files -u) ]] || fail "unmerged files"
  c rev-parse -q --verify MERGE_AUTOSTASH >/dev/null && fail "an autostash is left"
}
has() { grep -qxF -- "$2" "$co/$1" || fail "$1 lacks the line '$2'"; }
hasnt() { grep -qxF -- "$2" "$co/$1" 2>/dev/null && fail "$1 still has the line '$2'"; }
snapshot() { # everything that must come back: files, folders, config, exclude, hooks, status, stash
  (
    cd "$co" || exit
    find . -path ./.git -prune -o -type f -print0 | sort -z | xargs -0r sha256sum
    find . -path ./.git -prune -o -type d -print | sort
    cat .git/config .git/info/exclude
    ls .git/hooks
    git status --porcelain
    git for-each-ref refs/stash
  )
}
same() { diff <(echo "$1") <(snapshot) >"$h/diff" || fail "checkout differs: $(cat "$h/diff")"; }
is_on() {
  is "depth on ours"
  has shell/Ui/Button.qml "button 20 depth"
  has shell/Ui/DepthSurface.qml "surface v1"
  [[ -x $co/.git/hooks/post-merge ]] || fail "no hook"
}
is_left_off() {
  is "depth off (left off"
  hasnt shell/Ui/Button.qml "button 20 depth"
  hasnt shell/Ui/qmldir "DepthSurface 1.0 DepthSurface.qml"
  [[ ! -e $co/shell/Ui/shaders && ! -e $co/.git/hooks/post-merge ]] || fail "left off, but files or the hook remain"
  grep -q omaneu "$co/.git/info/exclude" && fail "left off, but exclude lines remain"
  c config --local --get pull.rebase >/dev/null && fail "left off, but pull.rebase remains"
  c config --local --get merge.autoStash >/dev/null && fail "left off, but merge.autoStash remains"
  c config --local --get pull.ff >/dev/null && fail "left off, but pull.ff remains"
  [[ $(wc -l <"$h/notified" 2>/dev/null) == 1 ]] || fail "not notified exactly once"
}

# ---- the cases
case_killed_apply() { # SIGKILL while git apply writes, during on and during off: nothing is lost, both commands still work
  local before
  sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
  sed -i 's/^style 35$/style 35 mine/' "$co/shell/Commons/Style.qml"
  before=$(snapshot)
  killed on depth
  must off depth
  says "interrupted"
  same_but_stash "$before"
  killed on depth
  must on depth
  is_on
  has shell/Ui/Button.qml "button 2 mine"
  has shell/Commons/Style.qml "style 35 mine"
  killed off depth
  must on depth
  is_on
  has shell/Ui/Button.qml "button 2 mine"
  has shell/Commons/Style.qml "style 35 mine"
  killed off depth
  must off depth
  same_but_stash "$before"
  # an edit made between the kill and the next run is kept in the stash list
  must on depth
  killed off depth
  echo "button later" >"$co/shell/Ui/Button.qml"
  must off depth
  same_but_stash "$before"
  c stash list | grep -q interrupted || fail "no stash entry of what was found"
  [[ $(c show 'stash@{0}:shell/Ui/Button.qml') == "button later" ]] || fail "the edit made after the kill was lost"
}
case_killed_then_pull() { # an update arrives before anyone reruns on or off: the hook puts the files back first
  sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
  must on depth
  killed off depth
  up shell/Ui/Button.qml 's/^button 38$/button 38 new/'
  up shell/Commons/Style.qml 's/^style 35$/style 35 new/'
  pull
  is_on
  has shell/Ui/Button.qml "button 2 mine"
  has shell/Ui/Button.qml "button 38 new"
  has shell/Commons/Style.qml "style 35 new"
  [[ $(c diff --numstat -- shell/README.md) == "" ]] || fail "README changed"
  # HEAD moved without the hook: the copies go to the stash list, the newer tree stays
  killed off depth
  c -c core.hooksPath=/dev/null commit -q --allow-empty -m moved
  must off depth
  says "stash list"
  [[ $(c show 'stash@{0}:shell/Ui/Button.qml') == *"button 2 mine"*"button 20 depth"* ]] || fail "the files before the kill were lost"
}
case_killed_then_edited() { # an edit made after a killed run, when an update comes before on or off
  must on depth
  killed off depth
  c checkout -q HEAD -- shell
  sed -i 's/^button 2$/button 2 later/' "$co/shell/Ui/Button.qml"
  up shell/Commons/Style.qml 's/^style 35$/style 35 new/'
  pull
  [[ $(c stash list -p) == *"+button 2 later"* ]] || fail "the edit made after the kill was lost"
}
case_killed_then_recloned() { # copies of a checkout that is gone must not wedge the next one
  sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
  must on depth
  killed off depth
  rm -rf "${co:?}"
  git clone -q "$h/upstream" "$co"
  sed -i "1s/.*/$(printf '%040d' 1)/" "$h/.local/state/omaneu/depth/applying" # a commit the new clone does not have
  must off depth
  says "could not be undone here"
  grep -q "button 2 mine" "$h"/.local/state/omaneu/depth-kept.*/before/shell/Ui/Button.qml || fail "the files were not kept"
  must on depth
  is_on
  # one that is only gone: forgetting it keeps the copies too
  killed off depth
  rm -rf "${co:?}" "${h:?}"/.local/state/omaneu/depth-kept.*
  must off depth
  grep -q "button 20 depth" "$h"/.local/state/omaneu/depth-kept.*/before/shell/Ui/Button.qml || fail "forgetting lost the files"
}
case_recover_fails() { # the hook cannot undo a killed run: its copies must survive the hook's own write
  local state=$h/.local/state/omaneu/depth
  must on depth
  killed off depth
  c checkout -q HEAD -- shell
  chmod 000 "$state/before/shell/Ui/Button.qml"
  up other.txt 's/^other 3$/other 3 new/'
  pull
  [[ -e $(echo "$h"/.local/state/omaneu/depth-kept.*/before/shell/Ui/Button.qml) ]] || fail "the copies are gone"
}
case_killed_hook() { # the update itself is killed while the hook applies the patch again
  sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
  must on depth
  up shell/Ui/Button.qml 's/^button 38$/button 38 new/'
  # a group that is not the dying shell's own is refused
  x env BASH_ENV="$work/kill.sh" KILL_GROUP=999999999 bash -c 'git apply -R "$1"' _ "$co" >"$h/out" 2>&1
  [[ $? == 97 ]] || fail "kill.sh did not refuse a foreign group: $(cat "$h/out")"
  # setsid: a process group of the test's own, whose id is the leader's pid
  # shellcheck disable=SC2016 # expanded by that shell
  x env BASH_ENV="$work/kill.sh" setsid -w bash -c 'KILL_GROUP=$$ exec git -C "$1" pull --ff-only' _ "$co" >"$h/pull" 2>&1 &&
    fail "the pull was not killed"
  rm -f "${co:?}/.git/index.lock"
  must off depth
  c stash list >"$h/stashes"
  [[ -s $h/stashes ]] || fail "nothing in the stash list"
  has shell/Ui/Button.qml "button 38 new"
  [[ -z $(c status --porcelain) ]] || fail "not clean: $(c status --porcelain)"
  c stash pop -q || fail "stash pop failed"
  has shell/Ui/Button.qml "button 2 mine"
}
dead_pull() { # what a pull killed after making its autostash leaves: the ref, and a clean work tree
  local commit
  commit=$(c stash create)
  c reset -q --hard
  c update-ref MERGE_AUTOSTASH "$commit"
}
case_dead_pull() { # the next pull would fail with "cannot lock ref"; on and off move the autostash to the stash list
  local action
  for action in off on; do
    must on depth
    sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
    dead_pull
    must "$action" depth
    says "stash list"
    c rev-parse -q --verify MERGE_AUTOSTASH >/dev/null && fail "$action: the autostash is left"
    [[ $(c show 'stash@{0}:shell/Ui/Button.qml') == *"button 2 mine"* ]] || fail "$action: the edit is not in the stash list"
    [[ $(c show 'stash@{0}:shell/Ui/Button.qml') != *"20 depth"* ]] || fail "$action: our patch is in the stash"
    up other.txt "s/^other $((${#action} + 1))\$/other new/"
    pull
    must off depth
    c stash pop -q || fail "$action: the stash does not pop"
    has shell/Ui/Button.qml "button 2 mine"
    c checkout -q -- shell
    c stash clear
  done
  # only depth's changes in it: nothing to keep
  must on depth
  dead_pull
  must off depth
  says "dropped"
  [[ -z $(c stash list) ]] || fail "an empty stash entry: $(c stash list)"
  # a git at work in the checkout: leave its autostash alone
  must on depth
  sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
  dead_pull
  mkfifo "$h/fifo"
  git -C "$co" cat-file --batch <"$h/fifo" >/dev/null &
  exec 8>"$h/fifo"
  local before
  before=$(snapshot)
  refused off depth
  says "git is at work"
  refused on depth
  same "$before"
  c rev-parse -q --verify MERGE_AUTOSTASH >/dev/null || fail "the autostash was taken from a running git"
  exec 8>&-
  wait
  must off depth
}
lose_record() { # lose_record HOW: depth's changes stay in the checkout, the record of them goes
  case $1 in
    stash) # git stash takes the changes, off cleans up, stash pop brings the lines back, without the new files
      c stash push -q && must off depth && c stash pop -q ;;
    deleted) rm -rf "${h:?}/.local/state/omaneu" ;;
    moved) mv "$co" "$h/moved" && co=$h/moved ;;
    empty) : >"$h/.local/state/omaneu/depth/checkout" ;;
  esac || fail "could not set up: $1"
}
case_adopt() {
  local how action before
  sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
  before=$(snapshot)
  for how in stash deleted moved empty; do
    for action in on off; do
      must on depth
      lose_record "$how"
      must "$action" depth
      if [[ $action == on ]]; then
        is_on
        has shell/Ui/Button.qml "button 2 mine"
        [[ $(c status --porcelain) != *'??'* ]] || fail "$how: new files are not excluded"
        must off depth
      fi
      same "$before"
      must off depth
      says "already off"
      if [[ $how == moved ]]; then mv "$co" "$h/omarchy" && co=$h/omarchy; fi
    done
  done
  # the settings from before cannot be known once the state is gone
  must on depth
  rm -rf "${h:?}/.local/state/omaneu"
  must off depth
  says "unknown"
  same "$before"
}
case_moved_then_pull() { # the hook still works in a checkout that was moved
  sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
  must on depth
  mv "$co" "$h/moved" && co=$h/moved
  up shell/Ui/Button.qml 's/^button 20$/button 20 upstream/'
  pull
  is_left_off
  has shell/Ui/Button.qml "button 2 mine"
}
case_committed() { # 'git commit -a' with depth on: off must not take away files the commit names
  local before base
  base=$(c rev-parse HEAD)
  must on depth
  c commit -qam mine
  before=$(snapshot)
  refused off depth
  says "commit"
  same "$before"
  is "depth on ours"
  must on depth
  says "already on"
  same "$before"
  # a merge runs the hook; it leaves the committed files be
  c merge -q --no-ff -m merge "$(c commit-tree "$base^{tree}" -p "$base" -m side)" >"$h/out" 2>&1 || fail "merge: $(cat "$h/out")"
  [[ -f $co/shell/Ui/DepthSurface.qml ]] || fail "the hook removed a file the commit names"
  c reset -q --hard HEAD~1
  # one of depth's lines edited and committed too: HEAD no longer holds the whole patch, but still names the new files
  sed -i 's/^button 20 depth$/button 20 mine/' "$co/shell/Ui/Button.qml"
  c commit -qam edited
  before=$(snapshot)
  refused off depth
  says "commit"
  same "$before"
  c reset -q --hard HEAD~1
  c revert --no-edit HEAD >/dev/null || fail "revert"
  must off depth
  is "depth off"
  [[ -z $(c status --porcelain) && ! -e $co/shell/Ui/DepthSurface.qml ]] || fail "not clean after revert and off"
}
case_upstream_names_ours() { # upstream's own text naming a file of ours is not the user's commit
  must on depth
  echo "// like DepthSurface" >"$h/upstream/shell/Ui/Theirs.qml"
  up other.txt 's/^other 3$/other 3 new/'
  pull
  is_on
  must off depth
  [[ -z $(c status --porcelain) && ! -e $co/shell/Ui/DepthSurface.qml ]] || fail "not clean after off: $(c status --porcelain)"
}
case_committed_and_pushed() { # depth committed, pushed, then an update pulled with other edits present
  must on depth
  c commit -qam mine
  git "${identity[@]}" -C "$h/upstream" pull -q "$co" main
  sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
  up other.txt 's/^other 3$/other 3 new/'
  pull
  has shell/Ui/Button.qml "button 20 depth"
  has shell/Ui/Button.qml "button 2 mine"
  [[ $(c diff --numstat) == $'1\t1\tshell/Ui/Button.qml' ]] || fail "more than the user's edit: $(c diff)"
  refused off depth
  says "commit"
  # and one of depth's lines edited, committed and pushed: HEAD holds only part of the patch, but still uses the new files
  sed -i 's/^button 20 depth$/button 20 mine/' "$co/shell/Ui/Button.qml"
  c commit -qam edited
  git "${identity[@]}" -C "$h/upstream" pull -q "$co" main
  c fetch -q
  refused off depth
  says "commit"
  [[ -e $co/shell/Ui/DepthSurface.qml ]] || fail "a file the commit uses was taken away"
}
case_roundtrip() {
  local before
  before=$(snapshot)
  must off depth
  says "already off"
  same "$before"
  is "depth off"
  must on depth
  says "omarchy-restart-shell"
  is_on
  [[ $(c config --local pull.rebase) == false && $(c config --local merge.autoStash) == true ]] || fail "config not set"
  [[ $(c status --porcelain) != *'??'* ]] || fail "new files are not excluded"
  [[ $(c status --porcelain) != *README* ]] || fail "docs were patched"
  cmp -s "$co/shell/Ui/shaders/depth.frag.qsb" "$work/look/depth/payload/files/shell/Ui/shaders/depth.frag.qsb" || fail "qsb differs"
  must on all
  says "already on"
  is_on
  must off depth
  says "omarchy-restart-shell"
  same "$before"
  must off all
  same "$before"
  refused on nothing
}
case_config_before() { # values the user had come back as they were
  local before
  c config --local pull.rebase true
  c config --local merge.autoStash false
  c config --local branch.main.rebase true
  c config --local branch.other.rebase merges
  c config --local pull.ff false
  before=$(cat "$co/.git/config")
  must on depth
  [[ $(c config --local branch.main.rebase) == false ]] || fail "the branch's rebase still wins"
  [[ $(c config --local branch.other.rebase) == false ]] || fail "another branch's rebase would win there"
  [[ $(c config --local pull.ff) == only ]] || fail "pull.ff not set"
  up other.txt 's/^other 5$/other 5 new/'
  pull
  is_on
  must off depth
  [[ $(cat "$co/.git/config") == "$before" ]] || fail "config not restored: $(diff <(echo "$before") "$co/.git/config")"
}
case_dirty_other() {
  local before
  echo mine >>"$co/other.txt"
  echo new-of-mine >"$co/mine.txt"
  c add mine.txt
  before=$(snapshot)
  must on depth
  must off depth
  same "$before"
  must on depth
  up shell/Commons/Style.qml 's/^style 35$/style 35 new/'
  pull
  is_on
  has other.txt mine
  [[ $(c status --porcelain mine.txt) == "A  mine.txt" && $(cat "$co/mine.txt") == new-of-mine ]] || fail "the added file was lost"
  has shell/Commons/Style.qml "style 35 new"
}
case_dirty_same() { # own edits in a file the patch changes
  local before
  sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
  before=$(snapshot)
  must on depth
  is_on
  has shell/Ui/Button.qml "button 2 mine"
  must off depth
  same "$before"
  must on depth
  up shell/Ui/Button.qml 's/^button 38$/button 38 new/'
  pull
  is_on
  has shell/Ui/Button.qml "button 2 mine"
  has shell/Ui/Button.qml "button 38 new"
  must off depth
  [[ $(c diff --numstat) == $'1\t1\tshell/Ui/Button.qml' ]] || fail "more than the user's edit is left: $(c diff)"
}
case_update_unrelated() {
  must on depth
  up other.txt 's/^other 3$/other 3 new/'
  pull
  is_on
  has other.txt "other 3 new"
  [[ ! -e $h/notified ]] || fail "notified about a good update"
  up shell/Ui/Button.qml 's/^button 1$/button 1 new\nbutton added/'
  pull
  is_on
  must off depth
  [[ -z $(c status --porcelain) ]] || fail "not clean after off: $(c status --porcelain)"
  up other.txt 's/^other 4$/other 4 new/'
  c config --local pull.rebase false # the global pull.rebase is back after off; nothing dirty, so it pulls
  pull
}
case_diverged() { # a hand-run 'git pull' of a diverged branch must refuse, not merge and write conflict markers
  must on depth
  echo mine >"$co/mine.txt"
  sed -i 's/^other 9$/other 9 mine/' "$co/other.txt"
  c add mine.txt
  c commit -qm mine -- mine.txt other.txt
  up other.txt 's/^other 9$/other 9 upstream/'
  x git -C "$co" pull >"$h/pull" 2>&1 && fail "a plain pull of a diverged branch went ahead"
  grep -q "fast-forward" "$h/pull" || fail "unexpected: $(cat "$h/pull")"
  clean_of_conflicts
  c rev-parse -q --verify MERGE_HEAD >/dev/null && fail "a merge is in progress"
  is_on
  must off depth
  c config --local --get pull.ff >/dev/null && fail "pull.ff remains"
}
is_clean_off() { # off leaves HEAD's files and nothing else, but for the user's line in Button.qml when there is one
  must off depth
  [[ $(c diff --numstat) == "${1:-}" && -z $(c ls-files --others --exclude-standard) ]] || fail "after off: $(c status --porcelain)"
  is "depth off"
}
case_update_near() { # an edit next to one of our lines: the strict patch no longer applies, git's merge is clean
  local state=$h/.local/state/omaneu/depth
  must on depth
  up shell/Ui/Button.qml 's/^button 18$/button 18 new/'
  pull
  is_on
  has shell/Ui/Button.qml "button 18 new"
  [[ ! -e $h/notified && ! -e $state.fit ]] || fail "notified, or the work folder is left"
  cmp -s "$state/payload/shipped" "$work/look/depth/payload/patch" || fail "the shipped patch is not kept"
  cmp -s "$state/payload/patch" "$state/payload/shipped" && fail "the applied patch is not a refit"
  must on depth
  says "already on"
  # a second update: refitted again, from the shipped patch
  up shell/Ui/Button.qml 's/^button 22$/button 22 new/'
  pull
  is_on
  has shell/Ui/Button.qml "button 22 new"
  # and back to the shipped one when upstream undoes its edits
  up shell/Ui/Button.qml 's/^button \(18\|22\) new$/button \1/'
  pull
  is_on
  cmp -s "$state/payload/patch" "$work/look/depth/payload/patch" || fail "the shipped patch is not applied again"
  up shell/Ui/Button.qml 's/^button 18$/button 18 new/'
  pull
  is_clean_off
}
case_refit_own_edits() {
  sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
  must on depth
  up shell/Ui/Button.qml 's/^button 18$/button 18 new/'
  pull
  is_on
  has shell/Ui/Button.qml "button 2 mine"
  has shell/Ui/Button.qml "button 18 new"
  is_clean_off $'1\t1\tshell/Ui/Button.qml'
  has shell/Ui/Button.qml "button 2 mine"
}
case_on_newer_head() { # 'on' after the update, in a blobless clone that never had the base's Button.qml
  local before
  git -C "$h/upstream" config uploadpack.allowFilter true
  up shell/Ui/Button.qml 's/^button 18$/button 18 new/'
  rm -rf "${co:?}"
  git clone -q --filter=blob:none "file://$h/upstream" "$co"
  c rev-list --objects --missing=print HEAD~1 | grep -q '^?' || fail "the clone has every blob"
  before=$(snapshot)
  must on depth
  is_on
  has shell/Ui/Button.qml "button 18 new"
  must off depth
  same "$before"
  # adopted again without a record of it
  must on depth
  rm -rf "${h:?}/.local/state/omaneu"
  must off depth
  same "$before"
}
case_base_missing() { # no base commit to merge from: left off, without asking the network
  must on depth
  sed -i "s/.*/$(printf '%040d' 1)/" "$h/.local/state/omaneu/depth/payload/base"
  up shell/Ui/Button.qml 's/^button 18$/button 18 new/'
  pull
  is_left_off
}
case_refit_does_not_compile() {
  must on depth
  up shell/Ui/Button.qml 's/^button 18$/button 18 new/'
  up shell/Commons/Style.qml 's/^style 38$/needs-plain/'
  pull
  has shell/Commons/Style.qml needs-plain
  is_left_off
  [[ -z $(c status --porcelain) ]] || fail "not clean: $(c status --porcelain)"
  refused on depth
  says "does not load"
}
case_real_quickshell() { # the probe itself, on real QML: LockView with a removed type, a syntax error, a missing import,
  # and a window (where quickshell stops compiling offscreen) with a property that does not exist
  command -v /usr/bin/quickshell >/dev/null || { echo "skip: no quickshell, the probe itself is not checked"; return; }
  local up=$h/qml proto=$h/qml-proto fault
  mkdir -p "$up/shell/plugins/lock" "$up/shell/plugins/polkit" "$up/shell/Ui"
  for fault in Button ToggleSwitch PanelSlider TextField HeroButton; do
    printf 'import QtQuick\n\nItem {}\n' >"$up/shell/Ui/$fault.qml"
  done
  printf 'import QtQuick\n\nItem {\n  Text {\n    text: "locked"\n  }\n}\n' >"$up/shell/plugins/lock/LockView.qml"
  printf 'import QtQuick\nimport Quickshell\n\nPanelWindow {\n  Text {\n    text: "password"\n  }\n}\n' >"$up/shell/plugins/polkit/PolkitAgent.qml"
  git "${identity[@]}" -C "$up" init -q
  git "${identity[@]}" -C "$up" add -A
  git "${identity[@]}" -C "$up" commit -qm base
  git clone -q "$up" "$h/qml-co" && co=$h/qml-co
  # shellcheck disable=SC2016 # sed expressions
  for fault in 's/text: "locked"/color: "red"/' 's/Text {/GoneType {/' 's/text: "locked"/text: ((/' '1a import qs.Gone' \
    's/text: "password"/color: "red"/' 's/text: "password"/gone: 1/'; do
    [[ $fault != *gone:* || -x /usr/lib/qt6/bin/qmllint ]] || { echo "skip: no qmllint, properties in windows are not checked"; continue; }
    rm -rf "${proto:?}" "${h:?}/qml-look"
    cp -a "$up" "$proto"
    if [[ $fault == *password* ]]; then sed -i "$fault" "$proto/shell/plugins/polkit/PolkitAgent.qml"
    else sed -i "$fault" "$proto/shell/plugins/lock/LockView.qml"; fi
    git "${identity[@]}" -C "$proto" commit -qam look
    make_look "$h/qml-look" "$proto"
    x env PATH=/usr/bin "$h/qml-look/extras" on depth >"$h/out" 2>&1
    if [[ $fault == *red* ]]; then
      grep -q "on in" "$h/out" || fail "$fault: good QML was refused: $(cat "$h/out")"
      x env PATH=/usr/bin "$h/qml-look/extras" off depth >"$h/out" 2>&1 || fail "off: $(cat "$h/out")"
    else
      says "does not load"
      [[ -z $(c status --porcelain) ]] || fail "$fault: left on"
    fi
  done
}
case_update_clash() {
  must on depth
  up shell/Ui/Button.qml 's/^button 20$/button 20 upstream/'
  pull
  has shell/Ui/Button.qml "button 20 upstream"
  is_left_off
  [[ -z $(c status --porcelain) && ! -e $h/.local/state/omaneu/depth.fit ]] || fail "not clean: $(c status --porcelain)"
  refused on depth
  says "does not fit"
  is "depth off (left off"
  must off depth
  is "depth off"
  [[ ! -e $h/.local/state/omaneu ]] || fail "state left behind"
}
case_clash_with_own_edits() { # own edits survive an update that drops depth
  sed -i 's/^button 2$/button 2 mine/' "$co/shell/Ui/Button.qml"
  echo mine >>"$co/other.txt"
  must on depth
  up shell/Ui/Button.qml 's/^button 20$/button 20 upstream/'
  pull
  is_left_off
  has shell/Ui/Button.qml "button 2 mine"
  has shell/Ui/Button.qml "button 20 upstream"
  has other.txt mine
}
case_own_edits_clash() { # the user's edit clashes, depth's lines do not
  sed -i 's/^other 7$/other 7 mine/' "$co/other.txt"
  must on depth
  up other.txt 's/^other 7$/other 7 upstream/'
  pull
  is_on
  has other.txt "other 7 upstream"
  [[ $(c show refs/stash:other.txt) == *"other 7 mine"* ]] || fail "the user's edit is not in the stash list"
  [[ $(c show refs/stash:shell/Ui/Button.qml) != *"20 depth"* ]] || fail "our patch is in the stash"
  grep -q "stash list" "$h/notified" || fail "not told where the edits are"
}
case_upstream_ships_our_file() {
  must on depth
  echo "upstream's own" >"$h/upstream/shell/Ui/DepthSurface.qml"
  up other.txt 's/^other 3$/other 3 new/'
  pull
  [[ $(cat "$co/shell/Ui/DepthSurface.qml") == "upstream's own" ]] || fail "upstream's file was changed"
  is_left_off
  [[ -z $(c status --porcelain) ]] || fail "not clean: $(c status --porcelain)"
  must off depth
  [[ $(cat "$co/shell/Ui/DepthSurface.qml") == "upstream's own" ]] || fail "off removed upstream's file"
}
case_collision_with_edited_lines() { # upstream ships one of our files while the user has edited one of our lines
  local autostash
  for autostash in true false; do
    must on depth
    sed -i 's/^button 20 depth$/button 20 mine/' "$co/shell/Ui/Button.qml"
    c config --local merge.autoStash "$autostash" # false: git leaves the changed files where they are
    echo "upstream's own $autostash" >"$h/upstream/shell/Ui/DepthSurface.qml"
    up other.txt "s/^other .*3.*/other $autostash/"
    pull
    [[ $(c show 'stash@{0}:shell/Ui/Button.qml') == *"button 20 mine"* ]] || fail "$autostash: the edit is not in the stash list"
    [[ -z $(c status --porcelain) ]] || fail "$autostash: patched files are left: $(c status --porcelain)"
    is "depth off (left off"
    [[ ! -e $co/.git/hooks/post-merge ]] || fail "$autostash: the hook is left"
    grep -q "stash list" "$h/notified" || fail "$autostash: not told"
    must off depth
    c stash clear
    git "${identity[@]}" -C "$h/upstream" rm -qf shell/Ui/DepthSurface.qml
    git "${identity[@]}" -C "$h/upstream" commit -qm drop
    pull
  done
}
case_user_changed_our_lines() {
  local before
  must on depth
  sed -i 's/^button 20 depth$/button 20 mine/' "$co/shell/Ui/Button.qml"
  before=$(snapshot)
  refused off depth
  says "Nothing was changed"
  same "$before"
  must on depth # idempotent: still on, the user's line stays
  says "already on"
  same "$before"
  echo "mine" >>"$co/shell/Ui/DepthSurface.qml"
  before=$(snapshot)
  must on depth
  same "$before"
  refused off depth
  sed -i '/^mine$/d' "$co/shell/Ui/DepthSurface.qml"
  before=$(snapshot)
  x "$look/uninstall.sh" >"$h/out" 2>&1 && fail "uninstall went ahead"
  says "Nothing removed"
  same "$before"
  up other.txt 's/^other 3$/other 3 new/'
  pull
  has shell/Ui/Button.qml "button 20 mine"
  is "depth on ours"
  c config --local --unset merge.autoStash # no autostash: the hook finds the edited lines in the work tree
  up other.txt 's/^other 4$/other 4 new/'
  pull
  has shell/Ui/DepthSurface.qml "surface v1"
  is "depth on ours"
  c config --local merge.autoStash true
  up shell/Ui/Button.qml 's/^button 20$/button 20 upstream/'
  pull
  has shell/Ui/Button.qml "button 20 upstream"
  is_left_off
  [[ $(c show refs/stash:shell/Ui/Button.qml) == *"button 20 mine"* ]] || fail "the user's edit was lost"
}
case_shell_does_not_load() {
  local before
  before=$(snapshot)
  look=$work/broken
  refused on depth
  says "does not load"
  same "$before"
  is "depth off"
  # without quickshell there is nothing to check with
  mkdir "$h/noqs"
  ln -s /usr/bin/* "$h/noqs/"
  rm "${h:?}/noqs/quickshell"
  x env PATH="$h/noqs" "$look/extras" on depth >"$h/out" 2>&1 || fail "without quickshell: $(cat "$h/out")"
  must off depth
  same "$before"
  # a tree that does not load without depth either says nothing about depth
  look=$work/look
  echo BROKEN >"$co/shell/Ui/Mine.qml"
  must on depth
  is_on
  rm "${co:?}/shell/Ui/Mine.qml"
  # an update that loads alone but not with depth
  up shell/Commons/Style.qml 's/^style 38$/needs-stock/'
  pull
  has shell/Commons/Style.qml needs-stock
  is_left_off
  [[ -z $(c status --porcelain) ]] || fail "not clean: $(c status --porcelain)"
  grep -q "does not load" "$h/notified" || fail "not told why"
  refused on depth
  says "does not load"
}
case_refuses() {
  local before
  printf '#!/bin/sh\necho theirs\n' >"$co/.git/hooks/post-merge"
  before=$(snapshot)
  refused on depth
  says "not ours"
  same "$before"
  rm "${co:?}/.git/hooks/post-merge"
  c config --local core.hooksPath .githooks
  before=$(snapshot)
  refused on depth
  says "core.hooksPath"
  same "$before"
  c config --local --unset core.hooksPath
  echo mine >"$co/shell/Ui/DepthSurface.qml"
  before=$(snapshot)
  refused on depth
  says "not overwriting"
  same "$before"
  rm "${co:?}/shell/Ui/DepthSurface.qml"
  sed -i 's/^button 20$/button 20 mine/' "$co/shell/Ui/Button.qml"
  before=$(snapshot)
  refused on depth
  says "does not fit"
  same "$before"
  is "depth off"
}
case_no_checkout() {
  rm -rf "${co:?}/.git"
  local before
  before=$(cd "$co" && find . -type f -print0 | sort -z | xargs -0 sha256sum)
  refused on depth
  says "not a git checkout"
  [[ $before == "$(cd "$co" && find . -type f -print0 | sort -z | xargs -0 sha256sum)" ]] || fail "files changed"
  is "depth off"
  must off depth
  [[ ! -e $h/.local/state/omaneu ]] || fail "state made"
}
case_half_done() { # a step fails: everything is undone. A patch removed by hand: off and on both cope
  local before
  before=$(snapshot)
  chmod a-w "$co/shell/Ui"
  refused on depth
  chmod u+w "$co/shell/Ui"
  says "undoing"
  same "$before"
  must on depth
  c checkout -q -- shell
  is "depth off"
  must on depth
  is_on
  rm "${co:?}/shell/Ui/shaders/depth.frag"
  must on depth
  [[ -f $co/shell/Ui/shaders/depth.frag ]] || fail "a missing new file was not put back"
  c checkout -q -- shell
  must off depth
  same "$before"
}
case_look_moved() { # the hook runs the installed copy
  cp -a "$look" "$h/look"
  look=$h/look
  must on depth
  rm -rf "${h:?}/look"
  look=$work/look
  up shell/Ui/Button.qml 's/^button 20$/button 20 upstream/'
  pull
  is_left_off
}
case_state_gone() { # the state folder was deleted: still no conflict markers
  must on depth
  rm -rf "${h:?}/.local/state/omaneu"
  up shell/Ui/Button.qml 's/^button 20$/button 20 upstream/'
  pull
  has shell/Ui/Button.qml "button 20 upstream"
  [[ $(c show refs/stash:shell/Ui/Button.qml) == *"button 20 depth"* ]] || fail "the changes were not kept in the stash list"
}
case_newer_version() {
  local before
  before=$(snapshot)
  must on depth
  look=$work/look2
  must on depth
  has shell/Ui/Button.qml "button 30 depth2"
  has shell/Ui/Button.qml "button 20 depth"
  has shell/Ui/DepthSurface.qml "surface v2"
  [[ ! -e $co/shell/Ui/shaders/depth.frag ]] || fail "a new file of the older version remains"
  must off depth
  same "$before"
  # one that does not fit leaves the applied one as it is
  look=$work/look
  must on depth
  sed -i 's/^button 30$/button 30 mine/' "$co/shell/Ui/Button.qml"
  look=$work/look2
  must on depth
  says "keeping the one already applied"
  is_on
  has shell/Ui/Button.qml "button 30 mine"
}
case_other_worktree_and_uninstall() {
  local before next
  before=$(snapshot)
  must on depth
  c worktree add -q -b side "$h/side" HEAD
  next=$(c commit-tree "HEAD^{tree}" -p HEAD -m next)
  c checkout -q -- shell # were the hook to act for the other worktree, it would patch this one again
  git "${identity[@]}" -c core.hooksPath="$co/.git/hooks" -C "$h/side" merge -q --ff-only "$next" >"$h/out" 2>&1 ||
    fail "merge in the other worktree: $(cat "$h/out")"
  hasnt shell/Ui/Button.qml "button 20 depth"
  [[ -z $(git -C "$h/side" status --porcelain) ]] || fail "the other worktree was touched"
  must on depth
  is_on
  c worktree remove --force "$h/side"
  c branch -qD side
  x "$look/uninstall.sh" >"$h/out" 2>&1 || fail "uninstall: $(cat "$h/out")"
  same "$before"
}

run_case() {
  name=$1 bad=0 h=$work/cases/$1 look=$work/look
  co=$h/omarchy
  mkdir -p "$h"
  printf '[pull]\n\trebase = true\n[user]\n\tname = t\n\temail = t@t\n' >"$h/.gitconfig"
  cp -a "$work/upstream" "$h/upstream"
  git clone -q "$h/upstream" "$co"
  "case_$1"
  return "$bad"
}

build_fixture || { echo "FAIL depth: the fixture could not be built"; exit 1; }
failed=0
declare -A pids=()
for fn in $(compgen -A function case_); do
  (run_case "${fn#case_}") >"$work/${fn#case_}.log" 2>&1 &
  pids[${fn#case_}]=$!
done
for name in "${!pids[@]}"; do
  if ! wait "${pids[$name]}"; then
    failed=1
    echo "FAIL $name"
  fi
  cat "$work/$name.log"
done
while read -r pid; do # every quickshell the guard started is gone again
  ! kill -0 "$pid" 2>/dev/null || { echo "FAIL depth: a quickshell probe (pid $pid) is still running"; failed=1; }
done <"$work/qs.pids"
((failed == 0)) && echo "depth: ${#pids[@]} cases ok"
exit "$failed"
