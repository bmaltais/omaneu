#!/bin/bash
# The `depth` extra: raised buttons and sunk wells, as a patch on the user's Omarchy git checkout.
#   depth.sh on PAYLOAD   apply PAYLOAD (patch, files/, base), or replace an older applied one with it
#   depth.sh off          take exactly our changes out again, keeping the user's own edits
#                         (on and off both adopt a checkout that has depth's changes without a record of them)
#   depth.sh status       "depth on ours", "depth off" or "depth off (left off: ...)", as omalook reads it
#   depth.sh post-merge   what the checkout's post-merge hook runs, from the installed copy of this file
#
# The patch changes tracked files; new files are copied beside it and listed in .git/info/exclude. `git pull --ff-only`
# (omarchy update) then needs pull.rebase=false and merge.autoStash=true in that checkout, and pull.ff=only keeps a plain
# `git pull` of a diverged branch from merging. A plain autostash leaves conflict markers when an update clashes, so the hook
# takes our patch out of the autostash, applies what is the user's only when it merges cleanly, and puts the patch back only
# when it fits. Everything it needs is in the state folder.
#
# When the shipped patch no longer applies to HEAD, git merges its change (on the payload's base commit) with HEAD, and a clean
# result is the patch applied (state/payload/patch; state/payload/shipped stays as made, and every refit starts from it).
# Merged code nobody has read is applied only if quickshell compiles it.
#
# Every write to the checkout's files is preceded by copies of them in state/before and a marker, state/applying. A run that
# finds the marker (an interrupted one: git apply deletes and rewrites files one by one) puts the files back first.
set -u

if [[ ${1:-} == post-merge ]]; then
  state=$(dirname -- "$(realpath -- "$0")")
else
  state=${XDG_STATE_HOME:-$HOME/.local/state}/omaneu/depth
fi
self=$(realpath -- "$0")
pay=$state/payload
own=$(dirname -- "$self")/payload # the payload beside this script, for off when the state has none
tag='# omaneu-depth'
co=

# Never inherit a repository from a caller (git sets these for hooks).
while read -r var; do unset "$var"; done < <(git rev-parse --local-env-vars 2>/dev/null)
# a committer for what goes to the stash list, whatever the checkout has
export GIT_AUTHOR_NAME=omaneu GIT_AUTHOR_EMAIL=omaneu@localhost GIT_COMMITTER_NAME=omaneu GIT_COMMITTER_EMAIL=omaneu@localhost

say() { echo "depth: $*"; }
warn() { echo "depth: $*" >&2; }
g() { git -C "$co" "$@"; }
# gi ARGS...: git against a throwaway index, so the checkout's own is left alone
gi() { GIT_INDEX_FILE=$index git -C "$co" "$@"; }

lock() {
  mkdir -p "${state%/*}" && exec 9<"${state%/*}" && flock -w 60 9 && return 0
  warn "another depth command is still running."
  return 1
}

patch_files() { git apply --numstat "$1/patch" | cut -f3; }
new_files() { [[ ! -d $1/files ]] || (cd "$1/files" && find . -type f | sed 's|^\./||' | LC_ALL=C sort); }
tracked() { g ls-files --error-unmatch -- "$1" >/dev/null 2>&1; }
common_dir() { g rev-parse --path-format=absolute --git-common-dir; }

is_checkout() { # is_checkout DIR: DIR is the top of a git work tree with a shell/ folder
  local top
  [[ -d $1/shell ]] && top=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) && [[ $(realpath -- "$top") == "$1" ]]
}

# head_has DIR: Omarchy's own files already contain the patch of DIR
head_has() {
  local index result=1
  index=$(mktemp -u)
  gi read-tree HEAD && gi apply -R --cached --check "$1/patch" 2>/dev/null && result=0
  rm -f "${index:?}"
  return "$result"
}

# committed: the checkout's own commits name a file that depth added (the user committed depth's changes, all or in part), so
# taking it away would break the shell. A name that upstream's branch has too is upstream's own text, unless a file depth
# patches uses it (committed and pushed).
names() { g grep -qwF -e "$1" "$2" -- "${@:3}" ':(exclude)*.md' 2>/dev/null; } # names NAME COMMIT PATH...
committed() {
  local file name
  local -a patched
  mapfile -t patched < <(patch_files "$pay")
  while read -r file; do
    name=${file##*/} name=${name%.qml}
    ! tracked "$file" && names "$name" HEAD shell && { ! names "$name" '@{upstream}' shell || names "$name" HEAD "${patched[@]}"; } &&
      return 0
  done < <(new_files "$pay")
  return 1
}

# patch_state DIR: applied, absent, or mixed (some of it is there, changed by someone)
patch_state() {
  local -a files
  mapfile -t files < <(patch_files "$1")
  if g diff --quiet HEAD -- "${files[@]}" 2>/dev/null; then echo absent
  elif g apply -R --check "$1/patch" 2>/dev/null; then
    if head_has "$1"; then echo absent; else echo applied; fi
  elif g apply --check "$1/patch" 2>/dev/null; then echo absent
  else echo mixed; fi
}

# ---------------------------------------------------------------- writes that can be interrupted
# stash_work MSG: what the work tree holds goes into git's stash list too, and stays as it is
stash_work() {
  local commit
  commit=$(g stash create) && [[ -n $commit ]] && g stash store -m "$1" "$commit"
}

# begin_write FILE...: copy the checkout's FILEs aside and set the marker, before something writes them
begin_write() {
  local file
  [[ ! -f $state/applying ]] || keep_copies || return 1 # of a run that could not be undone
  rm -rf "${state:?}/before" && mkdir -p "$state/before" || return 1
  for file; do
    [[ -e $co/$file || -L $co/$file ]] || continue
    mkdir -p "$(dirname "$state/before/$file")" && cp -a "$co/$file" "$state/before/$file" || return 1
  done
  { g rev-parse HEAD && printf '%s\n' "$@"; } >"$state/applying.new" && mv "$state/applying.new" "$state/applying"
}
end_write() { rm -f "${state:?}/applying" && rm -rf "${state:?}/before"; }

prune_dirs() { # prune_dirs FILE: the folders under shell/ that removing FILE left empty
  local dir
  dir=$(dirname "$1")
  while [[ $dir != . && $dir != shell ]] && rmdir "${co:?}/${dir:?}" 2>/dev/null; do dir=$(dirname "$dir"); done
  return 0
}

# copy_back FILE...: the FILEs as begin_write found them; one that was not there goes
copy_back() {
  local file result=0
  for file; do
    if [[ -e $state/before/$file || -L $state/before/$file ]]; then
      cmp -s "$state/before/$file" "$co/$file" ||
        { mkdir -p "$(dirname "$co/$file")" && cp -a --remove-destination "$state/before/$file" "$co/$file"; } || result=1
    else
      rm -f "${co:?}/${file:?}" && prune_dirs "$file" || result=1
    fi
  done
  return "$result"
}

# tree_with_copies TREE FILE...: TREE with the tracked FILEs as begin_write found them
tree_with_copies() {
  local index file mode blob result=0
  index=$(mktemp -u)
  gi read-tree "$1" || result=1
  shift
  for file; do
    g cat-file -e "$base:$file" 2>/dev/null || continue
    if [[ -e $state/before/$file ]]; then
      mode=$(gi ls-files -s -- "$file" | cut -d' ' -f1)
      blob=$(g hash-object -w --path="$file" "$state/before/$file") &&
        gi update-index --add --cacheinfo "${mode:-100644},$blob,$file" || result=1
    else
      gi update-index --force-remove -- "$file" || result=1
    fi
  done
  ((result)) || gi write-tree || result=1
  rm -f "${index:?}"
  return "$result"
}

# keep_copies: the copies of a write that cannot be undone here move beside the state folder
keep_copies() {
  local kept
  kept=$(mktemp -d "${state%/*}/depth-kept.XXXXXX") && mv "$state/before" "$state/applying" "$kept/" &&
    warn "an earlier run was interrupted and could not be undone here; the files it had are in $kept."
}

# recover: undo a write that never finished. When HEAD has moved since (an update), the work tree is the update's: the
# copies then go into the running pull's autostash, or else into the stash list.
recover() {
  local base file tree autostash
  local -a files
  [[ -f $state/applying ]] || return 0
  { read -r base && mapfile -t files; } <"$state/applying" || return 1
  if ! g cat-file -e "$base^{commit}" 2>/dev/null; then # the copies are of another checkout
    keep_copies
    return
  fi
  if [[ $(g rev-parse HEAD) == "$base" ]]; then
    stash_work "omaneu: the files as found after an interrupted depth run" || true # in case somebody edited them since
    copy_back "${files[@]}" || { warn "could not put the files back after an interrupted run; see $state/before."; return 1; }
    warn "an earlier run was interrupted; the files of $co are back as they were before it."
  else
    if autostash=$(g rev-parse -q --verify MERGE_AUTOSTASH) && [[ $(g rev-parse "$autostash^1") == "$base" ]]; then
      # the copies replace the autostash's files, edits made since the kill with them
      g stash store -m "omaneu: your edits from before the update, after an interrupted depth run" "$autostash" &&
        warn "an earlier run was interrupted; the edits found are in 'git -C $co stash list' too." &&
        tree=$(tree_with_copies "$autostash^{tree}" "${files[@]}") &&
        g update-ref MERGE_AUTOSTASH "$(g commit-tree "$tree" -p "$base" -p "$autostash^2" -m autostash)" || return 1
    else
      tree=$(tree_with_copies "$base" "${files[@]}") || return 1
      if [[ $tree != "$(g rev-parse "$base^{tree}")" ]]; then
        g stash store -m "omaneu: the files from before an interrupted depth run" "$(g commit-tree "$tree" -p "$base" \
          -p "$(g commit-tree "$base^{tree}" -p "$base" -m index)" -m "interrupted run")" || return 1
        warn "an earlier run was interrupted and the checkout has moved on since; the files it had are in 'git -C $co stash list'."
      fi
      for file in "${files[@]}"; do # what the new commits left alone still gets its copy back
        ! g diff --quiet "$base" HEAD -- "$file" || copy_back "$file" || return 1
      done
    fi
    for file in "${files[@]}"; do # the new files of ours, perhaps half written, are not the update's
      tracked "$file" || copy_back "$file" || return 1
    done
  fi
  end_write
}

# write_payload CMD...: run CMD, which writes depth's files; interrupted or failed, they go back as they were
write_payload() {
  local -a files
  mapfile -t files < <({ patch_files "$pay"; new_files "$pay"; } | LC_ALL=C sort -u)
  begin_write "${files[@]}" || return 1
  if "$@"; then
    end_write
    return
  fi
  copy_back "${files[@]}" && end_write
  return 1
}
patch_in() { new_files_copy && g apply --whitespace=nowarn "$pay/patch"; }
patch_out() { g apply -R --whitespace=nowarn "$pay/patch"; }

# ---------------------------------------------------------------- git config
# One line per key in $state/config: key, our value, whether it was set before (0|1), the value it had.
config_keys() {
  echo "pull.rebase false"
  echo "pull.ff only"
  echo "merge.autoStash true"
  # a branch's own rebase setting wins over pull.rebase
  g config --local --name-only --get-regexp '^branch\..*\.rebase$' | LC_ALL=C sort -u | sed 's/$/ false/'
}
config_check() {
  local key _
  while read -r key _; do
    (($(g config --local --get-all "$key" | wc -l) < 2)) && continue
    warn "$key is set more than once in the config of $co; leave one value, then run this again. Nothing was changed."
    return 1
  done < <(config_keys)
}
# config_set [adopting]: record the values from before, then set ours. When adopting, a key that has our value and no record
# was most likely set by us: it is recorded as unset, and said.
config_set() {
  local key ours had old unknown=
  touch "$state/config" || return 1
  while read -r key ours; do
    cut -f1 "$state/config" | grep -qxF "$key" && continue
    if old=$(g config --local --get "$key"); then had=1; else had=0 old=; fi
    if [[ ${1:-} == adopting && $had == 1 && $old == "$ours" ]]; then had=0 old='' unknown+=" $key"; fi
    printf '%s\t%s\t%s\t%s\n' "$key" "$ours" "$had" "$old" >>"$state/config"
  done < <(config_keys)
  [[ -z $unknown ]] || warn "the git settings from before depth are unknown: 'off' will remove$unknown from $co/.git/config."
  while IFS=$'\t' read -r key ours _; do g config --local "$key" "$ours" || return 1; done <"$state/config"
}
config_restore() { # a value changed since we set it is the user's, and stays
  local key ours had old result=0
  [[ -f $state/config ]] || return 0
  while IFS=$'\t' read -r key ours had old; do
    [[ $(g config --local --get "$key") == "$ours" ]] || continue
    if ((had)); then g config --local "$key" "$old"; else g config --local --unset "$key"; fi || result=1
  done <"$state/config"
  return "$result"
}

# ---------------------------------------------------------------- the hook, the exclude lines, the new files
hook_file() { echo "$(common_dir)/hooks/post-merge"; }
hook_ours() { [[ -f $(hook_file) ]] && grep -qxF "$tag" "$(hook_file)"; }
hook_check() {
  local hook
  if g config --get core.hooksPath >/dev/null; then
    warn "core.hooksPath is set for $co, so its hooks are somebody else's; not touching them. Nothing was changed."
    return 1
  fi
  hook=$(hook_file)
  [[ ! -e $hook && ! -L $hook ]] && return 0
  hook_ours && return 0
  warn "$hook exists and is not ours; not overwriting it. Move it away, then run this again. Nothing was changed."
  return 1
}
hook_text() { # without its script (the state folder deleted) it still keeps git from merging the autostash
  cat <<HOOK
#!/bin/bash
$tag
# The depth extra of omaneu put this here; 'extras off depth' removes it. It never fails a pull.
script=$(printf '%q' "$state/depth.sh")
if [[ -x \$script ]]; then
  "\$script" post-merge || true
elif [[ \$(pwd -P) == $(printf '%q' "$co") ]] && stash=\$(git rev-parse -q --verify MERGE_AUTOSTASH); then
  git update-ref --create-reflog -m "your edits from before the update" refs/stash "\$stash" && git update-ref -d MERGE_AUTOSTASH
  echo "depth: its files are gone, so local changes were not put back: see 'git stash list'." >&2
fi
exit 0
HOOK
}
hook_install() {
  local hook
  hook=$(hook_file)
  mkdir -p "${hook%/*}" && hook_text >"$hook.new" && chmod +x "$hook.new" && mv "$hook.new" "$hook"
}
hook_remove() {
  local hook
  hook_ours || return 0
  hook=$(hook_file)
  rm -f "${hook:?}"
}

exclude_ours() { grep -qxF "$tag begin" "$(common_dir)/info/exclude" 2>/dev/null; }
exclude_remove() {
  local file
  file=$(common_dir)/info/exclude
  # both marks, or sed would delete to the end of the file
  [[ -f $file ]] && grep -qxF "$tag begin" "$file" && grep -qxF "$tag end" "$file" || return 0
  sed -i "/^$tag begin\$/,/^$tag end\$/d" "$file"
}
exclude_add() {
  local file
  file=$(common_dir)/info/exclude
  exclude_remove && mkdir -p "${file%/*}" || return 1
  [[ ! -s $file || -z $(tail -c1 "$file") ]] || echo >>"$file"
  { echo "$tag begin"; new_files "$pay" | sed 's|^|/|'; echo "$tag end"; } >>"$file"
}

# new_files_check DIR: DIR's new files can be written without overwriting anyone's file
new_files_check() {
  local file
  while read -r file; do
    if tracked "$file"; then
      warn "Omarchy ships its own $file; not overwriting it. Nothing was changed."
      return 1
    fi
    [[ -e $co/$file || -L $co/$file ]] || continue
    cmp -s "$1/files/$file" "$co/$file" || cmp -s "$pay/files/$file" "$co/$file" && continue
    warn "$co/$file exists and is not ours; not overwriting it. Nothing was changed."
    return 1
  done < <(new_files "$1")
}
new_files_copy() { # only the missing ones: one that is there is either the same or the user's edit of ours
  local file
  while read -r file; do
    [[ -e $co/$file ]] && continue
    mkdir -p "$(dirname "$co/$file")" && cp -p "$pay/files/$file" "$co/$file" || return 1
  done < <(new_files "$pay")
}
new_files_modified() {
  local file
  while read -r file; do
    ! tracked "$file" && [[ -e $co/$file ]] && ! cmp -s "$pay/files/$file" "$co/$file" && echo "$file"
  done < <(new_files "$pay")
}
new_files_remove() { # only untracked ones that are still as we wrote them
  local file
  while read -r file; do
    if tracked "$file" || ! cmp -s "$pay/files/$file" "$co/$file"; then continue; fi
    rm -f "${co:?}/${file:?}"
    prune_dirs "$file"
  done < <(new_files "$pay")
}

# Everything but the patch itself: new files, exclude lines, config, hook.
unhook() {
  new_files_remove
  exclude_remove
  config_restore || return 1 # the record of the old values stays for another try
  hook_remove
}

forget() { # drop the state folder; the folder above holds the install's own state
  local above=${state%/*}
  [[ ! -f $state/applying ]] || keep_copies || return 1
  rm -f "${state:?}/checkout" # first: without it the rest is never used
  rm -rf "${state:?}"
  rmdir "${above:?}" 2>/dev/null || true
}

# ---------------------------------------------------------------- does the shell still load
# lint DIR FILE...: properties set that do not exist. Offscreen, quickshell stops compiling at a PanelWindow (the password
# prompt, the bar, the menus); qmllint does not. Says nothing without qmllint.
lint() {
  local dir=$1 file lint=/usr/lib/qt6/bin/qmllint
  local -a there=()
  shift
  [[ -x $lint ]] || return 0
  for file; do [[ $file != *.qml || ! -f $dir/$file ]] || there+=("$file"); done
  mkdir -p "$dir/import" && ln -sfn "$dir/shell" "$dir/import/qs"
  (cd "$dir" && timeout -k 2 30 "$lint" --missing-property warning -I import -I /usr/lib/qt6/qml "${there[@]}" 2>&1 9<&-) |
    sed -n 's/\x1b\[[0-9;]*m//g; s/^Warning: \(.*\.qml\):[0-9:]* \(Could not find property.*\)/\1 \2/p'
}

# probe DIR FILE...: in a quickshell of our own with no display, Hyprland or message bus, create the main shared controls of
# DIR/shell and compile (never create: plugins, the lock and the password prompt stay inert) each QML FILE that is there.
# What fails goes to DIR/errors, without line numbers. Fails when quickshell does not get through it.
probe() {
  local dir=$1 pid file list=
  shift
  for file; do [[ $file != *.qml || ! -f $dir/$file ]] || list+="\"${file#shell/}\","; done
  cat >"$dir/shell/probe.qml" <<PROBE
import QtQuick
import Quickshell

ShellRoot {
  id: root
  function check(file, create) {
    const c = Qt.createComponent("file://$dir/shell/" + file) // a file URL, as the shell loads its plugins
    if (c.status === Component.Ready && (!create || c.createObject(root))) return
    for (const line of (c.errorString() || "not created").split("\\n")) if (line) console.log("probe-error " + file + " " + line)
  }
  Component.onCompleted: {
    for (const name of ["Button", "ToggleSwitch", "PanelSlider", "TextField", "HeroButton"]) check("Ui/" + name + ".qml", true)
    for (const file of [$list]) check(file, false)
  }
}
PROBE
  # the log is emptied here, not by the job's redirection: the loop below must not read what an earlier probe wrote
  mkdir -p "$dir/run" && chmod 700 "$dir/run" && : >"$dir/log" || return 1
  env -i PATH="$PATH" LANG=C.UTF-8 HOME="$dir" OMARCHY_PATH="$dir" QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR="$dir/run" \
    QML_DISABLE_DISK_CACHE=1 DBUS_SESSION_BUS_ADDRESS=unix:path=/dev/null DBUS_SYSTEM_BUS_ADDRESS=unix:path=/dev/null \
    timeout -k 2 15 quickshell -p "$dir/shell/probe.qml" >"$dir/log" 2>&1 9<&- &
  pid=$!
  while ! grep -q 'Configuration Loaded' "$dir/log" && kill -0 "$pid" 2>/dev/null; do sleep 0.1; done
  kill "$pid" 2>/dev/null # timeout passes it on to its quickshell
  wait "$pid" 2>/dev/null
  { sed -n 's/\x1b\[[0-9;]*m//g; s/\.qml:[0-9:]*/.qml/g; s/.*probe-error //p' "$dir/log"; lint "$dir" "$@"; } |
    LC_ALL=C sort >"$dir/errors"
  grep -q 'Configuration Loaded' "$dir/log"
}

# breaks_shell: the patched shell has an error the same tree without depth does not have. Never true without quickshell (a
# refit is then never made). A refit that cannot be compared counts as broken.
breaks_shell() {
  local dir file result=1 loaded=0 refit=0
  local -a files
  command -v quickshell >/dev/null || return 1
  cmp -s "$pay/patch" "$(shipped "$pay")" || refit=1
  dir=$(mktemp -d) || return $((!refit))
  mapfile -t files < <(patch_files "$pay"; new_files "$pay")
  if cp -a "$co/shell" "$dir/shell"; then
    probe "$dir" "${files[@]}" && loaded=1
    if ((!loaded)) || [[ -s $dir/errors ]]; then
      mv "$dir/errors" "$dir/patched"
      while read -r file; do tracked "$file" || rm -f "${dir:?}/${file:?}"; done < <(new_files "$pay")
      if (cd "$dir" && GIT_CEILING_DIRECTORIES=${dir%/*} git apply -R --whitespace=nowarn "$pay/patch") &&
        probe "$dir" "${files[@]}"; then
        if ((!loaded)) || [[ -n $(LC_ALL=C comm -23 "$dir/patched" "$dir/errors") ]]; then result=0; fi
      elif ((refit)); then
        result=0
      fi
    fi
  elif ((refit)); then
    result=0
  fi
  rm -rf "${dir:?}"
  return "$result"
}

# ---------------------------------------------------------------- off
turn_off() {
  local patch_is modified
  if [[ ! -f $state/checkout ]]; then forget; return 0; fi
  co=$(cat "$state/checkout")
  if ! is_checkout "$co"; then
    warn "${co:-the recorded checkout} is no longer a git checkout; forgetting it."
    forget
    return 0
  fi
  if [[ ! -f $pay/patch ]]; then # the payload is gone and nothing adopted the checkout: only our settings are left
    unhook && forget
    return
  fi
  tidy || return 1
  if committed; then
    warn "depth's changes are in a commit of $co, so taking its files out would break the shell."
    warn "undo that commit (git -C $co revert), then run this again. Nothing was changed."
    return 1
  fi
  patch_is=$(patch_state "$pay")
  if [[ $patch_is == mixed ]]; then
    local -a files
    mapfile -t files < <(patch_files "$pay")
    warn "cannot take depth out cleanly: lines it changed were edited since, in: $(g diff --name-only HEAD -- "${files[@]}" | paste -sd ' ')"
    warn "undo your edits to those lines ('git -C $co diff' shows them), then run this again. Nothing was changed."
    return 1
  fi
  modified=$(new_files_modified | paste -sd ' ')
  if [[ -n $modified ]]; then
    warn "cannot take depth out cleanly: you changed $modified (added by depth). Move it away, then run this again. Nothing was changed."
    return 1
  fi
  if [[ $patch_is == applied ]] && ! write_payload patch_out; then
    warn "could not take the patch out of $co. Nothing was changed."
    return 1
  fi
  unhook || return 1
  forget
}

# ---------------------------------------------------------------- a patch for a newer HEAD
# shipped DIR: DIR's patch as the look made it; DIR/patch in the state folder may be a refit of it
shipped() { if [[ -f $1/shipped ]]; then echo "$1/shipped"; else echo "$1/patch"; fi; }

# fit DIR OUT: OUT becomes DIR with a patch for HEAD: the shipped one when HEAD takes it, else what git makes by merging it,
# on the payload's base commit, with HEAD. When neither works, the shipped one stays, and does not apply.
fit() {
  local out=$2 patch index base tree merged
  rm -rf "${out:?}"
  [[ -f $1/patch ]] || return 0
  patch=$(shipped "$1")
  cp -R "$1" "$out" && cp "$patch" "$out/shipped" && cp "$patch" "$out/patch" || return 1
  index=$(mktemp -u)
  if ! { gi read-tree HEAD && gi apply --cached --check "$out/shipped" 2>/dev/null; }; then
    local -x GIT_NO_LAZY_FETCH=1 # the hook must not wait for the network
    # no renames: a file of ours that moved upstream is a conflict, not a patch to some other file
    if command -v quickshell >/dev/null && base=$(cat "$out/base") && g cat-file -e "$base^{commit}" 2>/dev/null &&
      gi read-tree "$base" && gi apply --cached "$out/shipped" 2>/dev/null && tree=$(gi write-tree --missing-ok) &&
      merged=$(g merge-tree --write-tree -X no-renames --merge-base="$base" HEAD "$tree" 2>/dev/null) &&
      g diff-tree -r -p --binary --full-index --no-renames HEAD "$merged" >"$out/refit" && [[ -s $out/refit ]]; then
      mv "$out/refit" "$out/patch"
    fi
  fi
  rm -f "${index:?}" "$out/refit"
}

# prefetch DIR: a blobless clone lacks the base's version of a file it never checked out. 'on' fetches them, in one go, so
# that the hook has them.
prefetch() {
  local -a files
  mapfile -t files < <(patch_files "$1")
  timeout 60 git -C "$co" diff-tree -r -p "$(cat "$1/base")" HEAD -- "${files[@]}" >/dev/null 2>&1 || true
}

# ---------------------------------------------------------------- a checkout without a record
# adopt PAYLOAD: $co has depth's lines (not committed), hook or exclude lines, and the state does not say so (deleted, the
# checkout moved, or 'git stash; off; stash pop'): make the state again, so that 'on' completes it and 'off' removes it.
adopt() {
  local from='' dir
  [[ -f $state/checkout && $(cat "$state/checkout") == "$co" && -f $pay/patch ]] && return 0
  for dir in "$pay" "$1"; do # what was applied, when the state still has it
    if [[ -f $dir/patch && $(patch_state "$dir") == applied ]]; then from=$dir; break; fi
  done
  if [[ -z $from ]]; then
    hook_ours || exclude_ours || return 0
    from=$1
    [[ ! -f $pay/patch ]] || from=$pay
    [[ -f $from/patch ]] || return 0
  fi
  config_check || return 1
  if ! { if [[ $from == "$pay" ]]; then install_script; else install_copy "$from"; fi &&
    echo "$co" >"$state/checkout" && config_set adopting; }; then
    warn "could not write $state."
    return 1
  fi
  warn "found depth in $co without a record of it; taking it on again."
}

# ---------------------------------------------------------------- on
# new_fits DIR: DIR's patch applies to the checkout once the applied one is taken out
new_fits() {
  local index result=1
  index=$(mktemp -u)
  gi read-tree HEAD && gi add -u && gi apply -R --cached "$pay/patch" 2>/dev/null &&
    gi apply --cached --check "$1/patch" 2>/dev/null && result=0
  rm -f "${index:?}"
  return "$result"
}

install_script() { # a copy of this script, where the hook runs it
  cp "$self" "$state/depth.sh.new" && chmod +x "$state/depth.sh.new" && mv "$state/depth.sh.new" "$state/depth.sh"
}
install_copy() { # install_copy DIR: the payload and this script
  mkdir -p "$state" && rm -rf "${pay:?}.new" && cp -R "$1" "$pay.new" && rm -rf "${pay:?}" && mv "$pay.new" "$pay" &&
    install_script
}

apply_all() { # every change to the checkout; turn_off undoes any part of it
  echo "$co" >"$state/checkout" && config_set && hook_install && exclude_add && write_payload patch_in
}

turn_on() {
  local src=$1 target=${OMARCHY_PATH:-/usr/share/omarchy} new=$state.fit
  [[ -f $src/patch ]] || { warn "$src has no patch."; return 1; }
  target=$(realpath -m -- "$target")
  if ! is_checkout "$target"; then
    warn "$target is not a git checkout of Omarchy, so depth is not available here. Nothing was changed."
    return 1
  fi
  if [[ -f $state/checkout ]]; then # another checkout that is still there gets depth taken out first
    co=$(cat "$state/checkout")
    if [[ $co != "$target" ]] && is_checkout "$co"; then turn_off || return 1; fi
  fi
  co=$target
  tidy || return 1
  if g rev-parse -q --verify MERGE_HEAD >/dev/null || [[ -n $(g ls-files -u) ]]; then
    warn "$co is in the middle of a merge; finish it first. Nothing was changed."
    return 1
  fi
  hook_check && config_check || return 1
  prefetch "$src"
  fit "$src" "$new" && adopt "$new" || return 1
  if [[ -f $state/checkout && $(cat "$state/checkout") != "$target" ]]; then # gone, and depth is not in this one
    turn_off || return 1
    co=$target
  fi

  if [[ -f $state/checkout ]]; then
    local patch_is keep=1
    patch_is=$(patch_state "$pay")
    if [[ $patch_is != absent ]] || committed; then
      if ! diff -rq "$new" "$pay" >/dev/null; then
        if [[ $patch_is == applied && -z $(new_files_modified) ]] && new_files_check "$new" && new_fits "$new"; then
          keep=0
        else
          say "the newer version does not fit this checkout; keeping the one already applied."
        fi
      fi
      if ((keep)); then # already on: put back whatever part of it went missing
        install_script && config_set && hook_install && exclude_add && write_payload new_files_copy || return 1
        say "already on in $co."
        return 0
      fi
    fi
    # an older version, a half-finished run, or the patch removed by hand
    turn_off || return 1
    co=$target
  fi

  new_files_check "$new" || return 1
  if ! g apply --check "$new/patch" 2>/dev/null; then
    warn "it does not fit $co (made for Omarchy commit $(head -c 12 "$src/base" 2>/dev/null)). Nothing was changed."
    return 1
  fi
  if ! install_copy "$new"; then
    warn "could not copy the patch to $state. Nothing was changed."
    forget
    return 1
  fi
  if ! apply_all; then
    warn "something went wrong; undoing."
    turn_off
    return 1
  fi
  if breaks_shell; then
    warn "with it a part of the shell of $co does not load, and without it it does; leaving depth off."
    turn_off
    return 1
  fi
  rm -f "${state:?}/left-off"
  say "on in $co. Run 'omarchy-restart-shell' to see it."
}

# off_command: turn off what the state records, or what OMARCHY_PATH turns out to have without a record
off_command() {
  co=
  [[ ! -f $state/checkout ]] || co=$(cat "$state/checkout")
  is_checkout "$co" || co=$(realpath -m -- "${OMARCHY_PATH:-/usr/share/omarchy}")
  if is_checkout "$co"; then
    tidy || return 1
    # with a usable record there is nothing to find, and a full disk must not keep depth on
    if [[ ! -f $pay/patch || ! -f $state/checkout || $(cat "$state/checkout") != "$co" ]]; then
      fit "$own" "$state.fit" && adopt "$state.fit" || return 1
    fi
  fi
  if [[ ! -f $state/checkout && ! -f $state/left-off ]]; then say "already off."; return 0; fi
  turn_off && say "off. Run 'omarchy-restart-shell' to see it."
}

# ---------------------------------------------------------------- status
status() {
  if [[ -f $state/left-off ]]; then echo "depth off (left off: an Omarchy update no longer fits)"; return; fi
  [[ -f $state/checkout ]] || { echo "depth off"; return; }
  co=$(cat "$state/checkout")
  if is_checkout "$co" && { [[ $(patch_state "$pay") != absent ]] || committed; }; then echo "depth on ours"; else echo "depth off"; fi
}

# ---------------------------------------------------------------- after a pull
notes=()
note() { warn "$1"; notes+=("$1"); }

stash= # the autostash of the running pull; global, so the EXIT trap can still read it

# own_tree: the autostash's tree without our patch; fails when the two cannot be separated
own_tree() {
  local index result=1
  # committed: depth's lines in the autostash are HEAD's, and taking them out would be a change of the work tree
  if committed; then g rev-parse "$stash^{tree}"; return; fi
  index=$(mktemp -u)
  gi read-tree "$stash" && gi apply -R --cached "$pay/patch" 2>/dev/null && gi write-tree && result=0
  rm -f "${index:?}"
  return "$result"
}

# keep_edits TREE MSG: TREE goes into git's stash list instead of letting git apply it, and the autostash is dropped
keep_edits() {
  local commit
  commit=$(g commit-tree "$1" -p "$stash^1" -p "$stash^2" -m "$2") &&
    g stash store -m "$2" "$commit" &&
    g update-ref -d MERGE_AUTOSTASH
}

# park TREE: keep_edits after an update
park() {
  keep_edits "$1" "your edits from before the update" &&
    note "Your own edits clash with the update. They are saved, not applied: see 'git -C $co stash list'."
}

git_running() { # a git process is at work in the checkout
  local pid dir
  for pid in $(pgrep -x git); do
    dir=$(readlink "/proc/$pid/cwd") && [[ $dir/ == "$co"/* ]] && return 0
  done
  return 1
}

# A pull that died after making its autostash leaves MERGE_AUTOSTASH holding the user's edits, and the next pull then
# fails with "cannot lock ref". Move it to the stash list.
leftover_autostash() {
  local tree
  stash=$(g rev-parse -q --verify MERGE_AUTOSTASH) || return 0
  ! g rev-parse -q --verify MERGE_HEAD >/dev/null || return 0
  if git_running; then
    warn "git is at work in $co; run this again when it has finished. Nothing was changed."
    return 1
  fi
  tree=$(own_tree) || tree="$stash^{tree}"
  if [[ $(g rev-parse "$tree") == "$(g rev-parse "$stash^1^{tree}")" ]]; then
    g update-ref -d MERGE_AUTOSTASH && warn "an interrupted pull left an autostash with only depth's changes in it; dropped."
  else
    keep_edits "$tree" "your edits, left by an interrupted pull" &&
      warn "an interrupted pull had put your edits aside; they are now in 'git -C $co stash list'."
  fi
}

# what an interrupted run or pull left behind, cleared before anything else
tidy() { recover && leftover_autostash; }

# apply_merged HEAD MERGED: the difference between the two trees, into the work tree
apply_merged() {
  local -a files
  [[ $1 == "$2" ]] && return 0
  mapfile -d '' -t files < <(g diff-tree -r -z --no-renames --name-only "$1" "$2")
  begin_write "${files[@]}" || return 1
  if g diff-tree -r -p --binary --full-index --no-renames "$1" "$2" | g apply --whitespace=nowarn; then
    end_write
    return
  fi
  copy_back "${files[@]}" && end_write
  return 1
}

# restore_edits: the autostash minus our patch, merged onto the new HEAD. The work tree is clean HEAD at this point.
restore_edits() {
  local mine merged head
  trap 'park "$stash^{tree}"' EXIT # whatever goes wrong, git must not merge the autostash itself
  if ! mine=$(own_tree); then mine=$(g rev-parse "$stash^{tree}") separable=0; fi
  head=$(g rev-parse "HEAD^{tree}")
  if [[ $mine != "$(g rev-parse "$stash^1^{tree}")" ]]; then
    if merged=$(g merge-tree --write-tree --merge-base="$stash^1^{tree}" "$head" "$mine" 2>/dev/null) &&
      apply_merged "$head" "$merged"; then
      kept=1
      # files the user had added are added again
      g diff-tree -r -z --no-renames --name-only --diff-filter=A "$head" "$merged" | (cd "$co" && xargs -0r git add --)
    else
      park "$mine" && trap - EXIT
      return
    fi
  fi
  g update-ref -d MERGE_AUTOSTASH && trap - EXIT
}

# The user's version of depth's lines cannot be separated from them, and the new files go: the whole tree goes to the stash
# list, the patched files back to HEAD.
set_aside() {
  local file
  stash_work "your edits from before depth was taken out" || return 1
  while read -r file; do
    ! g cat-file -e "HEAD:$file" 2>/dev/null || g checkout -q HEAD -- "$file"
  done < <(patch_files "$pay")
  note "Your edits to depth's lines are saved, not applied: see 'git -C $co stash list'."
}

leave_off() { # leave_off REASON
  [[ $(patch_state "$pay") != applied ]] || write_payload patch_out
  unhook
  rm -f "${state:?}/checkout" # first: without it the rest is never used
  rm -rf "${pay:?}" "${state:?}/config" "${state:?}/depth.sh"
  : >"$state/left-off"
  note "$1 depth (raised buttons, sunk wells), so it is left off. Run 'omarchy-restart-shell'."
}

post_merge() {
  local top separable=1 kept=0 collision=0 file misfit="The update no longer fits"
  [[ -f $state/checkout ]] || return 0
  co=$(cat "$state/checkout")
  top=$(git rev-parse --show-toplevel 2>/dev/null) && top=$(realpath -- "$top") || return 0
  if [[ $top != "$co" ]]; then
    ! is_checkout "$co" || return 0 # another worktree
    co=$top                         # the checkout has moved
    echo "$co" >"$state/checkout"
  fi
  lock || true
  recover || true
  if stash=$(g rev-parse -q --verify MERGE_AUTOSTASH); then
    restore_edits
  else # git left the changed files of the work tree as they were, the user's version of our lines with them
    separable=0 kept=1
  fi

  while read -r file; do tracked "$file" && collision=1; done < <(new_files "$pay")
  if committed; then : # the user's commits hold depth now; taking files away would break them
  elif ((collision)); then
    if ((separable == 0)) && [[ $(patch_state "$pay") == mixed ]]; then set_aside; fi
    leave_off "$misfit"
  elif [[ $(patch_state "$pay") == applied ]]; then :
  elif fit "$pay" "$state.fit" && g apply --check "$state.fit/patch" 2>/dev/null; then
    { install_copy "$state.fit" && write_payload patch_in; } || leave_off "$misfit"
  elif ((separable == 0 && kept)) && [[ $(patch_state "$pay") == mixed ]]; then : # the user's version of our lines is in
  else leave_off "$misfit" # never while our lines are still there: the new files would go from under them
  fi
  if [[ -f $pay/patch && $(patch_state "$pay") == applied ]] && breaks_shell; then
    leave_off "After the update the shell does not load with"
  fi

  rm -rf "${state:?}.fit"
  ((${#notes[@]} == 0)) || ! command -v notify-send >/dev/null || notify-send "Neumorphism depth" "${notes[*]}" || true
}

locked() { # locked CMD...: under the lock; a run that changes nothing leaves no empty state folder
  local result above=${state%/*}
  lock && "$@"
  result=$?
  rm -rf "${state:?}.fit"
  rmdir "${above:?}" 2>/dev/null
  return "$result"
}

case ${1:-} in
  on) locked turn_on "${2:?usage: depth.sh on PAYLOAD}" ;;
  off) locked off_command ;;
  status) status ;;
  post-merge) post_merge ;;
  *) echo "usage: depth.sh on PAYLOAD | off | status | post-merge" >&2; exit 2 ;;
esac
