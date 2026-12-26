#!/bin/zsh -f
#   scripts/test-upgrade.zsh [step table to test instead of the repo's]
root=${0:A:h:h}; t=$(mktemp -d); h=$t/home; fails=0
steps=$h/.config/dotfiles/upgrade-steps; bin=$t/brew/bin; node=$h/.nvm/versions/node/v24.1.0/bin
mkdir -p $steps:h $bin $node $h/.local/bin $h/.cargo/bin $h/.claude/plugins $h/.aiglobal $h/code/agents
cp ${1:-$root/home/private_dot_config/dotfiles/upgrade-steps} $steps
for f in upgrade rulesync-sync; do cp $root/home/dot_local/bin/executable_$f $h/.local/bin/$f; chmod +x $h/.local/bin/$f; done

stub() {
  rm -f -- $1
  print -r -- "#!/bin/sh
echo \"${1:t} \$*\" >> $t/log
$2" > $1; chmod +x $1
}
print -r -- "#!/bin/sh
echo \"\${0##*/} \$*\" >> $t/log" > $t/stub; chmod +x $t/stub
link() { ln -f $t/stub $1; }   # macOS scans every new executable on its first run
shadow_real_commands() {
  while read -r id tool mark cmd; do
    for s in ${tool%@self} ${cmd%% *}; do [[ $s == (*[/~]*|*_*|\#*|) ]] || link $bin/$s; done
  done < $steps
}
shadow_real_commands
rm $bin/rulesync-sync
stub $bin/softwareupdate 'echo "* Label: Command Line Tools for Xcode-1.0"; echo "* Label: macOS 99-1"'
for s in sudo nix nix-channel nvim fish; do link $bin/$s; done
stub $bin/gh 'echo token'
stub $h/.local/bin/codex
mkdir -p $h/.tmux/plugins/tpm/bin; stub $h/.tmux/plugins/tpm/bin/update_plugins
stub $h/.local/bin/claude 'case $* in *broken@m*) exit 1 ;; esac'
stub $h/.local/bin/rulesync-restore-binaries '[ ! -e $HOME/restore-fails ]'
stub $node/rulesync; stub $node/npx
# npm like the real one: an update that names no package moves npm itself.
stub $node/npm "case \"\$*\" in
  ls*) echo '{\"dependencies\":{\"npm\":{},\"foo\":{},\"@a/b\":{}}}' ;;
  'update -g'|*' npm'*) echo 12.2.3 > $t/npm-version ;;
esac"
print 'nvm() { case "$2" in default) echo ${NVM_DEFAULT:-v24.1.0} ;; node) echo v24.1.0 ;; esac }' > $h/.nvm/nvm.sh
stub $bin/go "case \"\$*\" in
  'env GOBIN') echo $h/go/bin ;;
  *bin/local) printf 'path ex.com/local\\nmod ex.com/local v0.0.0-2026\\n' ;;
  *bin/tool) printf 'path ex.com/tool\\nmod ex.com/tool v1.0.0 h1:x=\\n' ;;
esac"
print -r -- '{"plugins":{"one@m":[{"scope":"user"}],"broken@m":[{"scope":"user"}],"two@m":[{"scope":"project","projectPath":"'$h'"}],
  "other@m":[{"scope":"project","projectPath":"/elsewhere"}],"core@builtin":[{"scope":"user"}]}}' > $h/.claude/plugins/installed_plugins.json

run() { env -i HOME=$h HOMEBREW_PREFIX=$t/brew NVM_DEFAULT=$NVM_DEFAULT PATH=/usr/bin:/bin "$@"; }
upgrade() { run $h/.local/bin/upgrade "$@"; }
fail() { print -r -- "FAIL $*"; (( fails++ )) }
check() {
  local name=$1 want=$2 pat=$3; shift 4; : > $t/log
  out=$("$@" 2>&1); local rc=$?; out+=$'\n'$(<$t/log)
  if (( rc == want )) && [[ $out == *$pat* ]]; then print "ok   $name"; else fail "$name (exit $rc): $out"; fi
}
without() { [[ $out != *$2* ]] || fail "$1: $out" }

check "bare prints usage"      0 "usage: upgrade <list" -- upgrade
[[ ! -s $t/log ]] || fail "bare ran steps"
check "-h"                     0 "usage: upgrade <list" -- upgrade -h
check "list -h"                0 "usage: upgrade list"  -- upgrade list -h
check "run -h"                 0 "usage: upgrade run"   -- upgrade run --help
check "unknown verb"           2 "unknown verb"         -- upgrade nope
check "unknown flag"           2 "unknown option"       -- upgrade run --nope
check "unknown step"           2 "no step named nope"   -- upgrade run nope
check "list shows the mark"    0 $'brew\tbrew upgrade\tattended'     -- upgrade list
check "list, bare PATH: nvm"   0 $'rulesync\trulesync-sync\tunattended' -- upgrade list
check "list --missing"         0 $'deno\tdeno@self'     -- upgrade list --missing
[[ $out == *$'gem\tgem@self'* && $out != *codex* ]] || fail "wrong owner for gem or codex: $out"
check "a copy Homebrew does not own is updated" 0 "codex update" -- upgrade run codex
check "a step found by its folder" 0 "update_plugins all" -- upgrade run tmux
check "macos only lists"       0 "softwareupdate --list" -- upgrade run macos
without "macos installed something" "--install"
check "xcode-clt installs only its own update" 0 "sudo softwareupdate --install Command Line Tools for Xcode-1.0" -- upgrade run xcode-clt
without "xcode-clt installed macOS" "install macOS"
NVM_DEFAULT=N/A check "nvm default not installed: newest used" 0 $'rulesync\t' -- upgrade list

check "a failure does not stop the rest" 1 "failed: plugins" -- upgrade run
[[ $out == *"rulesync generate"* ]] || fail "steps after the failure did not run: $out"
check "--skip"                 0 "done"                 -- upgrade run --skip plugins
check "--greedy reaches brew"  0 "brew upgrade --greedy" -- upgrade run --greedy brew
check "no --greedy by default" 0 "brew upgrade"         -- upgrade run brew npm
without "--greedy leaked into a default run" --greedy
check "named missing reported" 1 "not installed: deno"  -- upgrade run deno

check "--unattended names what it left out" 0 "left out (attended only): xcode-clt mas brew" -- upgrade run --unattended --skip plugins
without "--unattended ran brew" "brew upgrade"; without "--unattended ran mise" "mise upgrade"
[[ $out == *"uv tool upgrade"* ]] || fail "--unattended ran no safe step: $out"
check "--unattended leaves out a named step" 0 "attended only): brew" -- upgrade run --unattended brew

print 11.19.1 > $t/npm-version
check "npm updates the other globals" 0 "npm update -g @a/b foo" -- upgrade run npm
[[ $(<$t/npm-version) == 11.* ]] || fail "npm moved itself to $(<$t/npm-version)"

mkdir -p $h/go/bin; link $h/go/bin/tool; link $h/go/bin/local
check "go: downloaded binaries" 0 "go install ex.com/tool@latest" -- upgrade run go
without "go replaced a local build" "ex.com/local@latest"

stub $bin/dotnet 'case "$*" in "tool list"*) printf "Package Id Version Commands\n---\nsometool 1.0 st\n" ;; esac'
check "dotnet: each tool by name" 0 "dotnet tool update --global sometool" -- upgrade run dotnet

stub $bin/tldr '[ "$(pwd -P)" = "$(cd "$HOME" && pwd -P)" ]'
check "steps run from the home folder" 0 "done" -- upgrade run tldr

mkdir -p $h/.asdf/shims; mv $bin/poetry $h/.asdf/shims/
check "a copy asdf owns is not self-updated" 1 "not installed: poetry" -- upgrade run poetry

check "plugins: user scope"    1 "claude plugin update one@m --scope user"    -- upgrade run plugins
[[ $out == *"plugin update two@m --scope project"* ]] || fail "home project plugin not updated: $out"
without "another folder's plugin updated" "other@m"; without "builtin plugin updated" "core@builtin"

mkdir -p $h/.claude/plugins/marketplaces/m/.claude-plugin
print '{"plugins":[{"name":"one"},{"name":"broken"}]}' > $h/.claude/plugins/marketplaces/m/.claude-plugin/marketplace.json
check "plugins: one its marketplace dropped" 1 "m no longer offers two" -- upgrade run plugins
without "a dropped plugin updated" "plugin update two@m"
[[ $out == *"plugin update one@m"* ]] || fail "an offered plugin not updated: $out"

check "skill-picks, no checkout" 0 "skipped: no dotrulesync checkout" -- upgrade run skill-picks
check "dotclaude, no checkout"   0 "skipped: no dotclaude checkout"   -- upgrade run dotclaude
g() { git -c user.name=t -c user.email=t@t -c core.hooksPath=/dev/null "$@" }
clone() {
  g init -q -b main $t/$1:t; mkdir -p $t/$1:t/$2:h; print -r -- $3 > $t/$1:t/$2; chmod +x $t/$1:t/$2
  g -C $t/$1:t add .; g -C $t/$1:t commit -qm x; g clone -q $t/$1:t $h/$1
}
clone code/agents/dotrulesync skill-picks/apply.mjs x
clone code/dotclaude sync.sh $'#!/bin/sh\necho "synced $*"'
check "skill-picks applies"      0 "skill-picks/apply.mjs" -- upgrade run skill-picks
[[ $out == *"skill-picks/check.mjs"* ]] || fail "picks not checked: $out"
stub $bin/node 'case $* in *check.mjs) exit 1 ;; esac'
check "skill-picks: a failed check warns" 0 "shows the wrong skills" -- upgrade run skill-picks
stub $bin/node 'case $* in *apply.mjs) exit 1 ;; esac'
check "skill-picks: a failed apply fails" 1 "failed: skill-picks" -- upgrade run skill-picks
rm $bin/node; link $bin/node
check "dotclaude syncs"          0 "synced personal"       -- upgrade run dotclaude
: > $h/code/dotclaude/dirty
check "dotclaude, dirty checkout" 0 "is not clean on main" -- upgrade run dotclaude
without "a dirty dotclaude synced" "synced personal"

check "rulesync-sync applies the picks" 0 "node $h/code/agents/dotrulesync/skill-picks/apply.mjs" -- upgrade run rulesync
: > $h/restore-fails
check "picks applied after a failure"   1 "node $h/code/agents/dotrulesync/skill-picks/apply.mjs" -- upgrade run rulesync
mv $h/.aiglobal $h/no-aiglobal
check "rulesync-sync, no ~/.aiglobal"   0 "skipped, no ~/.aiglobal" -- upgrade run rulesync

stub $bin/asker 'cat > /dev/null; echo "answered: $SSH_ASKPASS_REQUIRE"'
print -rn -- $'# mine\nmine asker unattended asker now' > $steps.local
check "per-machine step listed"  0 $'mine\tasker now\tunattended' -- upgrade list
check "per-machine step runs"    0 "asker now"             -- upgrade run mine
mkfifo $t/open   # opened for reading and writing, it never ends
check "no terminal: a prompt gets end of file" 0 "answered: force" -- eval '/usr/bin/perl -e "alarm 5; exec @ARGV" \
  env -i HOME=$h HOMEBREW_PREFIX=$t/brew $h/.local/bin/upgrade run mine <> $t/open'
print -r -- $'mine asker unattended asker now\nghost ghost unattended ghost' > $steps.local
for s in chezmoi usage gum; do stub $bin/$s; done
check "doctor reads the per-machine file" 1 "more need tools it does not have" -- \
  run PATH=$bin:/usr/bin:/bin $root/cli/dotfiles doctor --offline
[[ $out == *"upgrade has $(upgrade list | grep -c .) steps"* && $(upgrade list) == *$'mine\t'* ]] || fail "doctor's count is wrong: $out"
print 'bad bad brew upgrade' > $steps.local
check "a line with no mark is refused" 1 "bad step line" -- upgrade run

rm -rf -- $t
exit $(( fails ? 1 : 0 ))
