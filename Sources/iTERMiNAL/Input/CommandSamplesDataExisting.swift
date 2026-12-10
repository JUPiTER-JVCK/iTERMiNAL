import Foundation

extension CommandSamples {
    static let existingText = #"""
@ arp -a
? (192.168.1.1) at 3c:22:fb:10:9a:01 on en0 ifscope [ethernet]
? (192.168.1.34) at a4:83:e7:5b:22:19 on en0 ifscope [ethernet]
? (192.168.1.255) at ff:ff:ff:ff:ff:ff on en0 ifscope [ethernet]

@ arp
? (192.168.1.1) at 3c:22:fb:10:9a:01 on en0 ifscope [ethernet]

@ arp -d
192.168.1.34 (192.168.1.34) deleted
! Forgets the address, so the Mac asks the network for it again.

@ brew --version
Homebrew 4.4.0

@ brew list
==> Formulae
git      jq       node     ripgrep  wget
==> Casks
firefox  rectangle

@ brew search
==> Formulae
ripgrep    ripgrep-all    ripsecrets
==> Casks
ripple

@ brew info
==> ripgrep: stable 14.1.1 (bottled)
Search tool like grep and The Silver Searcher
Installed
/opt/homebrew/Cellar/ripgrep/14.1.1 (13 files, 6.4MB)
License: Unlicense
==> Dependencies
Required: pcre2

@ brew install
==> Downloading ripgrep--14.1.1.arm64.bottle.tar.gz
==> Pouring ripgrep--14.1.1.arm64.bottle.tar.gz
/opt/homebrew/Cellar/ripgrep/14.1.1: 13 files, 6.4MB

@ brew uninstall
Uninstalling /opt/homebrew/Cellar/ripgrep/14.1.1... (13 files, 6.4MB)

@ brew update
==> Updating Homebrew...
Updated 2 taps (homebrew/core and homebrew/cask).
==> New Formulae
ruff-lsp

@ brew upgrade
==> Upgrading 2 outdated packages:
git 2.47.0 -> 2.47.1
node 23.2.0 -> 23.3.0

@ brew outdated
git (2.47.0) < 2.47.1
node (23.2.0) < 23.3.0

@ brew cleanup
Removing: /Users/you/Library/Caches/Homebrew/git--2.47.0... (7.1MB)
==> This operation has freed approximately 412MB of disk space.

@ brew services
Name       Status  User File
postgresql started you  ~/Library/LaunchAgents/homebrew.mxcl.postgresql.plist
redis      none

@ brew doctor
Your system is ready to brew.

@ brew leaves
git
jq
node
ripgrep

@ brew deps
pcre2

@ brew uses
bat
fzf

@ brew pin
! Keeps this formula at its current version when you upgrade.

@ brew bundle
Using git
Using jq
Installing ripgrep
`brew bundle` complete! 3 Brewfile dependencies now installed.

@ caffeinate
! Keeps the Mac awake until you stop it with ⌃C. Nothing prints.

@ cargo new
     Created binary (application) `hello` package

@ cargo init
     Created binary (application) package

@ cargo build
   Compiling hello v0.1.0 (/Users/you/projects/hello)
    Finished `dev` profile [unoptimized + debuginfo] target(s) in 0.61s

@ cargo run
    Finished `dev` profile [unoptimized + debuginfo] target(s) in 0.02s
     Running `target/debug/hello`
Hello, world!

@ cargo test
   Compiling hello v0.1.0 (/Users/you/projects/hello)
     Running unittests src/main.rs
running 2 tests
test tests::adds ... ok
test tests::parses ... ok
test result: ok. 2 passed; 0 failed; 0 ignored

@ cargo check
    Checking hello v0.1.0 (/Users/you/projects/hello)
    Finished `dev` profile [unoptimized + debuginfo] target(s) in 0.28s

@ cargo clippy
    Checking hello v0.1.0 (/Users/you/projects/hello)
    Finished `dev` profile [unoptimized + debuginfo] target(s) in 0.74s

@ cargo fmt
! Rewrites the source files in the standard style. Nothing prints.

@ cargo add
      Adding serde v1.0.215 to dependencies

@ cargo remove
    Removing serde from dependencies

@ cargo update
    Updating crates.io index
     Locking 3 packages to latest compatible versions

@ cargo doc
 Documenting hello v0.1.0 (/Users/you/projects/hello)
   Generated /Users/you/projects/hello/target/doc/hello/index.html

@ cargo clean
     Removed 214 files, 38.2MiB total

@ cargo install
  Installing ripgrep v14.1.1
    Finished `release` profile [optimized] target(s) in 41.20s
   Installed package `ripgrep v14.1.1` (executable `rg`)

@ cargo search
serde = "1.0.215"    # A generic serialization/deserialization framework
serde_json = "1.0.133"    # A JSON serialization file format

@ cargo tree
hello v0.1.0 (/Users/you/projects/hello)
└── serde v1.0.215

@ cargo publish
   Uploading hello v0.1.0
    Uploaded hello v0.1.0 to registry `crates-io`

@ cargo --version
cargo 1.83.0

@ curl
<!doctype html>
<html>
<head><title>Example Domain</title></head>
<body><h1>Example Domain</h1></body>
</html>

@ curl -I
HTTP/2 200
content-type: text/html; charset=UTF-8
content-length: 1256
cache-control: max-age=604800
date: Thu, 03 Dec 2026 09:30:00 GMT

@ curl -i
HTTP/2 200
content-type: application/json

{"ok":true}

@ curl -o
  % Total    % Received % Xferd  Average Speed
100  1256  100  1256    0     0   9812      0 --:--:-- --:--:--
! Saves the reply to the file you named.

@ curl -O
  % Total    % Received % Xferd  Average Speed
100 4821k  100 4821k    0     0  6210k      0 --:--:-- --:--:--
! Saves the file under the name it has on the server.

@ curl -s
{"id":1,"name":"ana","city":"lisbon"}

@ curl -X POST
{"id":8,"created":true}

@ curl -d
{"id":8,"created":true}

@ curl -v
* Trying 93.184.216.34:443...
* Connected to example.com (93.184.216.34) port 443
> GET / HTTP/2
> Host: example.com
< HTTP/2 200
< content-type: text/html

@ date
Thu Dec  3 09:30:00 WET 2026

@ date +%Y-%m-%d
2026-12-03

@ date +%s
1796290200

@ date -u
Thu Dec  3 09:30:00 UTC 2026

@ date -v+1d
Fri Dec  4 09:30:00 WET 2026

@ date -v-1d
Wed Dec  2 09:30:00 WET 2026

@ defaults read
{
    AppleShowAllFiles = 1;
    ShowPathbar = 1;
    ShowStatusBar = 1;
}

@ defaults write
! Changes the saved setting. The app notices when it is next opened.

@ defaults delete
! Removes the saved setting, so the app goes back to its default.

@ defaults domains
com.apple.dock, com.apple.finder, com.apple.Safari, com.apple.Terminal, NSGlobalDomain

@ defaults find
Found 1 keys in domain 'com.apple.finder': {
    ShowPathbar = 1;
}

@ defaults read-type
Type is boolean

@ defaults export
! Writes every setting of the app to the file as a property list.

@ defaults import
! Replaces the app's settings with the ones in the file.

@ df
Filesystem     512-blocks      Used Available Capacity iused      ifree %iused  Mounted on
/dev/disk3s1s1  965595304  22548000 412880520     6%  425932 2064402600    0%   /
/dev/disk3s5    965595304 506912440 412880520    56% 3120055 2064402600    0%   /System/Volumes/Data

@ df -h
Filesystem       Size    Used   Avail Capacity  Mounted on
/dev/disk3s1s1  460Gi    11Gi   197Gi     6%    /
/dev/disk3s5    460Gi   242Gi   197Gi    56%    /System/Volumes/Data

@ df -H
Filesystem       Size    Used   Avail Capacity  Mounted on
/dev/disk3s1s1   494G     12G    211G     6%    /

@ diskutil list
/dev/disk0 (internal, physical):
   #:                       TYPE NAME                    SIZE       IDENTIFIER
   0:      GUID_partition_scheme                        *500.3 GB   disk0
   1:             Apple_APFS_ISC Container disk1         524.3 MB   disk0s1
   2:                 Apple_APFS Container disk3         494.4 GB   disk0s2
/dev/disk4 (external, physical):
   #:                       TYPE NAME                    SIZE       IDENTIFIER
   0:     FDisk_partition_scheme                        *32.0 GB    disk4
   1:                  Apple_HFS BACKUP                  32.0 GB    disk4s1

@ diskutil info
   Device Identifier:         disk4s1
   Volume Name:               BACKUP
   Mounted:                   Yes
   Mount Point:               /Volumes/BACKUP
   File System Personality:   Journaled HFS+
   Disk Size:                 32.0 GB
   Volume Free Space:         21.4 GB

@ diskutil mount
Volume BACKUP on disk4s1 mounted

@ diskutil unmount
Volume BACKUP on disk4s1 unmounted

@ diskutil unmountDisk
Unmount of all volumes on disk4 was successful

@ diskutil eject
Disk disk4 ejected

@ diskutil eraseDisk
Started erase on disk4
Unmounting disk
Creating the partition map
Formatting disk4s2 as APFS with name USB
Finished erase on disk4

@ diskutil verifyVolume
Started file system verification on disk4s1 (BACKUP)
The volume BACKUP appears to be OK
Finished file system verification

@ diskutil repairVolume
Started file system repair on disk4s1 (BACKUP)
The volume BACKUP appears to be OK
Finished file system repair

@ diskutil rename
Volume on disk4s1 renamed to ARCHIVE

@ diskutil apfs list
APFS Containers (1 found)
+-- Container disk3
    Capacity Ceiling:      494.4 GB
    Capacity In Use:       270.8 GB
    +-> Volume disk3s1  Macintosh HD
    +-> Volume disk3s5  Data

@ docker ps
CONTAINER ID   IMAGE          COMMAND                  STATUS        PORTS                  NAMES
8f2c1a9b4d10   nginx:latest   "/docker-entrypoint.…"   Up 2 hours    0.0.0.0:8080->80/tcp   web
3b7e90c2aa51   postgres:17    "docker-entrypoint.s…"   Up 2 hours    5432/tcp               db

@ docker ps -a
CONTAINER ID   IMAGE          COMMAND                  STATUS                    NAMES
8f2c1a9b4d10   nginx:latest   "/docker-entrypoint.…"   Up 2 hours                web
3b7e90c2aa51   postgres:17    "docker-entrypoint.s…"   Up 2 hours                db
c91d44e7f002   alpine         "sh"                     Exited (0) 3 days ago     old-job

@ docker images
REPOSITORY   TAG       IMAGE ID       CREATED       SIZE
nginx        latest    a72860cb95fd   2 weeks ago   188MB
postgres     17        f1ffa3d5e2b1   3 weeks ago   435MB
atlas        dev       5d0e6c1b9e77   2 hours ago   94MB

@ docker run
Unable to find image 'nginx:latest' locally
latest: Pulling from library/nginx
Status: Downloaded newer image for nginx:latest
8f2c1a9b4d10c7e52f0b6a1d

@ docker exec
root@8f2c1a9b4d10:/#

@ docker logs
2026/12/03 09:12:01 [notice] start worker processes
192.168.1.34 - - [03/Dec/2026:09:14:22] "GET / HTTP/1.1" 200 615

@ docker stop
web

@ docker start
web

@ docker restart
web

@ docker rm
old-job

@ docker rmi
Untagged: alpine:latest
Deleted: sha256:91d44e7f0021

@ docker build
[+] Building 8.4s (9/9) FINISHED
 => [1/4] FROM docker.io/library/node:22-alpine
 => [4/4] COPY . .
 => naming to docker.io/library/atlas:dev

@ docker pull
latest: Pulling from library/nginx
Status: Downloaded newer image for nginx:latest

@ docker push
The push refers to repository [docker.io/you/atlas]
dev: digest: sha256:5d0e6c1b9e77 size: 1572

@ docker compose up
[+] Running 3/3
 ✔ Network atlas_default  Created
 ✔ Container atlas-db-1   Started
 ✔ Container atlas-web-1  Started

@ docker compose down
[+] Running 3/3
 ✔ Container atlas-web-1  Removed
 ✔ Container atlas-db-1   Removed
 ✔ Network atlas_default  Removed

@ docker compose logs
db-1   | database system is ready to accept connections
web-1  | listening on port 3000

@ docker compose ps
NAME          IMAGE         SERVICE   STATUS         PORTS
atlas-db-1    postgres:17   db        Up 2 minutes   5432/tcp
atlas-web-1   atlas:dev     web       Up 2 minutes   0.0.0.0:3000->3000/tcp

@ docker compose
[+] Running 2/2
 ✔ Container atlas-db-1   Running
 ✔ Container atlas-web-1  Running

@ docker system prune
Deleted Containers:
c91d44e7f002
Total reclaimed space: 312.4MB

@ docker system df
TYPE            TOTAL     ACTIVE    SIZE      RECLAIMABLE
Images          3         2         717MB     94MB (13%)
Containers      3         2         24MB      12MB (50%)

@ docker stats
CONTAINER ID   NAME   CPU %   MEM USAGE / LIMIT     NET I/O
8f2c1a9b4d10   web    0.02%   9.1MiB / 7.66GiB      1.2kB / 0B
3b7e90c2aa51   db     0.15%   38.4MiB / 7.66GiB     940B / 0B

@ docker inspect
[
    {
        "Id": "8f2c1a9b4d10",
        "State": { "Status": "running" },
        "NetworkSettings": { "IPAddress": "172.17.0.2" }
    }
]

@ docker cp
Successfully copied 2.05kB

@ docker volume ls
DRIVER    VOLUME NAME
local     atlas_pgdata

@ docker network ls
NETWORK ID     NAME            DRIVER    SCOPE
f0a1b2c3d4e5   bridge          bridge    local
9a8b7c6d5e4f   atlas_default   bridge    local

@ docker version
Client: Version 27.3.1
Server: Version 27.3.1

@ dscacheutil -q user
name: you
password: ********
uid: 501
gid: 20
dir: /Users/you
shell: /bin/zsh
gecos: You

@ dscacheutil -q group
name: staff
password: *
gid: 20
users: root

@ dscacheutil -q host
name: example.com
ip_address: 93.184.216.34

@ dscacheutil -flushcache
! Empties the cache of looked-up names. Nothing prints.

@ dscacheutil
name: you
uid: 501
gid: 20
dir: /Users/you

@ dscacheutil -statistics
Unable to get details from the cache node

@ env
HOME=/Users/you
USER=you
SHELL=/bin/zsh
PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin
LANG=en_GB.UTF-8
EDITOR=vim

@ env -i
! Runs the command with an empty environment.

@ git status
On branch main
Your branch is up to date with 'origin/main'.

Changes not staged for commit:
        modified:   src/parser.swift

Untracked files:
        src/ui/theme.swift

@ git status -s
 M src/parser.swift
?? src/ui/theme.swift

@ git log
commit 4f2a91c8d3 (HEAD -> main, origin/main)
Author: you <you@example.com>
Date:   Thu Dec 3 09:12:00 2026

    Fix the parser's handling of empty lines

commit 8b0e5d17aa
Author: ana <ana@example.com>
Date:   Wed Dec 2 17:40:00 2026

    Add theme colours

@ git log --oneline
4f2a91c (HEAD -> main, origin/main) Fix the parser's handling of empty lines
8b0e5d1 Add theme colours
c3d7f40 Parse coordinates
a19be02 Initial commit

@ git log --graph
* 4f2a91c (HEAD -> main) Fix the parser's handling of empty lines
*   8b0e5d1 Merge branch 'theme'
|\
| * 77c1d2e Add theme colours
|/
* c3d7f40 Parse coordinates

@ git diff
diff --git a/src/parser.swift b/src/parser.swift
@@ -12,4 +12,5 @@ func parse(_ line: String) {
     let parts = line.split(separator: ",")
-    return Point(parts)
+    guard parts.count == 2 else { return nil }
+    return Point(parts)
 }

@ git diff --stat
 src/parser.swift | 3 ++-
 1 file changed, 2 insertions(+), 1 deletion(-)

@ git show
commit 4f2a91c8d3
Author: you <you@example.com>

    Fix the parser's handling of empty lines

diff --git a/src/parser.swift b/src/parser.swift
+    guard parts.count == 2 else { return nil }

@ git branch
  fix/empty-lines
* main
  theme

@ git branch -a
  fix/empty-lines
* main
  remotes/origin/main
  remotes/origin/theme

@ git branch -vv
  fix/empty-lines 9d1c0aa Skip blank rows
* main            4f2a91c [origin/main] Fix the parser's handling of empty lines

@ git branch -d
Deleted branch fix/empty-lines (was 9d1c0aa).

@ git branch -D
Deleted branch fix/empty-lines (was 9d1c0aa).

@ git branch -m
! Renames the branch. Nothing prints.

@ git remote -v
origin  git@github.com:you/atlas.git (fetch)
origin  git@github.com:you/atlas.git (push)

@ git remote
origin

@ git init
Initialized empty Git repository in /Users/you/projects/atlas/.git/

@ git clone
Cloning into 'atlas'...
remote: Enumerating objects: 214, done.
Receiving objects: 100% (214/214), 1.02 MiB | 4.10 MiB/s, done.

@ git add
! Stages the changes, ready for the next commit. Nothing prints.

@ git add -p
@@ -12,4 +12,5 @@
+    guard parts.count == 2 else { return nil }
(1/1) Stage this hunk [y,n,q,a,d,e,?]?

@ git commit
[main 4f2a91c] Fix the parser's handling of empty lines
 1 file changed, 2 insertions(+), 1 deletion(-)

@ git push
To github.com:you/atlas.git
   8b0e5d1..4f2a91c  main -> main

@ git push --delete
To github.com:you/atlas.git
 - [deleted]         theme

@ git pull
Updating 8b0e5d1..4f2a91c
Fast-forward
 src/parser.swift | 3 ++-

@ git fetch
From github.com:you/atlas
   8b0e5d1..4f2a91c  main       -> origin/main

@ git switch
Switched to branch 'theme'

@ git switch -c
Switched to a new branch 'fix/empty-lines'

@ git checkout
Switched to branch 'theme'

@ git merge
Updating 8b0e5d1..4f2a91c
Fast-forward
 src/parser.swift | 3 ++-

@ git merge --abort
! Gives up the merge and puts the files back.

@ git rebase
Successfully rebased and updated refs/heads/main.

@ git cherry-pick
[main 1c9a7e3] Skip blank rows
 1 file changed, 4 insertions(+)

@ git revert
[main e50b2fd] Revert "Add theme colours"
 1 file changed, 12 deletions(-)

@ git reset
Unstaged changes after reset:
M       src/parser.swift

@ git restore
! Puts the file back as it was. The edits are gone. Nothing prints.

@ git restore --staged
! Unstages the file; your edits stay.

@ git stash
Saved working directory and index state WIP on main: 4f2a91c Fix the parser

@ git stash list
stash@{0}: WIP on main: 4f2a91c Fix the parser's handling of empty lines
stash@{1}: On theme: half-done colours

@ git stash pop
On branch main
Changes not staged for commit:
        modified:   src/parser.swift
Dropped refs/stash@{0}

@ git tag
v0.1.0
v0.2.0
v1.0.0

@ git tag -a
! Creates the tag. Nothing prints.

@ git blame
4f2a91c8 (you 2026-12-03 09:12  1) import Foundation
c3d7f40b (ana 2026-11-30 14:02  2)
c3d7f40b (ana 2026-11-30 14:02  3) struct Point {

@ git clean
Removing build/
Removing notes.tmp

@ git clean -n
Would remove build/
Would remove notes.tmp

@ git reflog
4f2a91c HEAD@{0}: commit: Fix the parser's handling of empty lines
8b0e5d1 HEAD@{1}: checkout: moving from theme to main
c3d7f40 HEAD@{2}: reset: moving to HEAD~1

@ git config
user.name=you
user.email=you@example.com
init.defaultbranch=main

@ git grep
src/parser.swift:12:    // TODO: handle quotes
src/ui/view.swift:40:    // TODO: dark mode

@ git bisect
Bisecting: 6 revisions left to test after this (roughly 3 steps)

@ git shortlog
    14  you
     9  ana
     2  ben

@ git rm
rm 'notes.txt'

@ git mv
! Renames the file and stages the rename.

@ git worktree
/Users/you/projects/atlas         4f2a91c [main]
/Users/you/projects/atlas-theme   77c1d2e [theme]

@ git submodule
 3f9a1c2 vendor/parser (v1.2.0)

@ git ls-files
.gitignore
build.sh
readme.md
src/main.swift
src/parser.swift

@ git rev-parse
4f2a91c8d3b7e610f9a2c4d5e8b1a0c3f6d9e2b4

@ git describe
v1.0.0-3-g4f2a91c

@ hdiutil create
...............................................................................
created: /Users/you/backup.dmg

@ hdiutil attach
/dev/disk5          	GUID_partition_scheme
/dev/disk5s1        	Apple_HFS                      	/Volumes/Backup

@ hdiutil detach
"disk5" ejected.

@ hdiutil verify
hdiutil: verify: checksum of "backup.dmg" is VALID

@ hdiutil convert
...............................................................................
created: /Users/you/out.dmg

@ hdiutil info
image-path      : /Users/you/backup.dmg
/dev/disk5s1    Apple_HFS    /Volumes/Backup

@ hdiutil makehybrid
Creating hybrid image...
created: /Users/you/disc.iso

@ hdiutil imageinfo
Format: UDZO
Format Description: UDIF read-only compressed (zlib)
Total Bytes: 52428800

@ hdiutil resize
! Changes the size of the disk image. Nothing prints.

@ hdiutil compact
Reclaimed 14.2 MB out of 120.0 MB possible.

@ hdiutil chpass
! Asks for the old password, then the new one.

@ hdiutil burn
! Burns the image to a disc in the drive.

@ ifconfig
en0: flags=8863<UP,BROADCAST,SMART,RUNNING,SIMPLEX,MULTICAST> mtu 1500
        ether a4:83:e7:5b:22:19
        inet 192.168.1.20 netmask 0xffffff00 broadcast 192.168.1.255
        status: active
lo0: flags=8049<UP,LOOPBACK,RUNNING,MULTICAST> mtu 16384
        inet 127.0.0.1 netmask 0xff000000

@ ifconfig -l
lo0 gif0 stf0 en0 en1 awdl0 bridge0 utun0

@ ifconfig down
! Turns the network interface off. Needs sudo.

@ ifconfig up
! Turns the network interface on. Needs sudo.

@ ipconfig getifaddr
192.168.1.20

@ ipconfig getoption
192.168.1.1

@ ipconfig getpacket
op = BOOTREPLY
yiaddr = 192.168.1.20
router (ip_mult): {192.168.1.1}
domain_name_server (ip_mult): {192.168.1.1}
lease_time (uint32): 0x15180

@ ipconfig getsummary
InterfaceType : WiFi
IPv4 : Addresses : 192.168.1.20
Router : 192.168.1.1

@ ipconfig getiflist
lo0 en0 en1

@ ipconfig set
! Asks the router for an address again. Needs sudo.

@ ipconfig
192.168.1.20

@ jq
{
  "id": 1,
  "name": "ana",
  "city": "lisbon"
}

@ jq -r
ana
ben
cy

@ jq -c
{"id":1,"name":"ana"}
{"id":2,"name":"ben"}

@ jq length
7

@ jq keys
[
  "amount",
  "city",
  "id",
  "name"
]

@ launchctl list
PID     Status  Label
388     0       com.apple.Finder
402     0       com.apple.Dock.agent
-       0       com.example.backup

@ launchctl print
com.example.backup = {
        state = waiting
        program = /Users/you/bin/backup.sh
        last exit code = 0
}

@ launchctl load
! Registers the job so it runs on its schedule.

@ launchctl unload
! Removes the job; it stops running.

@ launchctl bootstrap
! Registers the job so it runs on its schedule.

@ launchctl bootout
! Stops the job and removes it.

@ launchctl kickstart
! Runs the job now.

@ launchctl enable
! Lets the job start again.

@ launchctl disable
! Stops the job from starting until it is enabled.

@ launchctl start
! Runs the job now.

@ launchctl stop
! Stops the running job.

@ launchctl getenv
/usr/bin:/bin:/usr/sbin:/sbin

@ launchctl setenv
! Sets the variable for apps started from now on.

@ launchctl blame
speculative

@ less
buy milk
call the bank
review the parser change
book flights for March
(END)

@ log show
2026-12-03 09:12:04.118 Atlas-Mac kernel[0]: en0: link up
2026-12-03 09:14:22.907 Atlas-Mac Safari[312]: Page loaded
2026-12-03 09:15:01.003 Atlas-Mac sshd[4120]: Accepted publickey for you

@ log stream
Filtering the log data using "process == "Safari""
2026-12-03 09:30:00.101 Atlas-Mac Safari[312]: Page loaded
2026-12-03 09:30:02.554 Atlas-Mac Safari[312]: Tab closed

@ log collect
Archive successfully written to /Users/you/system_logs.logarchive

@ log erase
! Deletes the stored logs. Needs sudo.

@ log config
! Changes how much is logged. Needs sudo.

@ log stats
total log events: 184,220

@ lsof
COMMAND   PID USER   FD   TYPE             DEVICE SIZE/OFF NODE NAME
Safari    312  you  cwd    DIR               1,16      640    2 /
node     4213  you   23u  IPv4 0x8f1a2b3c4d5e6f70      0t0  TCP *:3000 (LISTEN)
Python   4388  you    3u  IPv4 0x1b2c3d4e5f607182      0t0  TCP *:8000 (LISTEN)

@ lsof -i
COMMAND  PID USER   FD   TYPE DEVICE SIZE/OFF NODE NAME
node    4213  you   23u  IPv4 0x8f1a      0t0  TCP *:3000 (LISTEN)
Python  4388  you    3u  IPv4 0x1b2c      0t0  TCP *:8000 (LISTEN)
Safari   312  you   41u  IPv4 0x77d0      0t0  TCP 192.168.1.20:52110->93.184.216.34:443 (ESTABLISHED)

@ lsof -t
4213

@ make
cc -c main.c -o main.o
cc main.o -o app

@ make -n
cc -c main.c -o main.o
cc main.o -o app

@ make clean
rm -f main.o app

@ make test
running tests...
all 12 tests passed

@ make install
install -m 755 app /usr/local/bin/app

@ mdfind
/Users/you/projects/atlas/report.pdf
/Users/you/Documents/quarterly report.pdf

@ mdfind -count
42

@ mdutil -s
/:
        Indexing enabled.

@ mdutil
/:
        Indexing enabled.

@ mdutil -E
/:
        Indexing enabled.
! Throws the index away; Spotlight builds it again.

@ netstat
Active Internet connections
Proto Recv-Q Send-Q  Local Address          Foreign Address        (state)
tcp4       0      0  192.168.1.20.52110     93.184.216.34.443      ESTABLISHED
tcp4       0      0  *.3000                 *.*                    LISTEN
tcp4       0      0  *.8000                 *.*                    LISTEN
tcp4       0      0  *.8080                 *.*                    LISTEN

@ netstat -rn
Routing tables
Destination        Gateway            Flags           Netif
default            192.168.1.1        UGScg             en0
127.0.0.1          127.0.0.1          UH                lo0
192.168.1.0/24     link#14            UCS               en0

@ netstat -i
Name  Mtu   Network       Address            Ipkts Ierrs    Opkts Oerrs  Coll
lo0   16384 127           127.0.0.1           8120     0     8120     0     0
en0   1500  192.168.1     192.168.1.20      214882     0    98121     0     0

@ netstat -s
tcp:
        98121 packets sent
        214882 packets received
        12 retransmit timeouts

@ networksetup -listallhardwareports
Hardware Port: Wi-Fi
Device: en0
Ethernet Address: a4:83:e7:5b:22:19

@ networksetup -listallnetworkservices
An asterisk (*) denotes that a network service is disabled.
Wi-Fi
Thunderbolt Bridge

@ networksetup -getinfo
DHCP Configuration
IP address: 192.168.1.20
Subnet mask: 255.255.255.0
Router: 192.168.1.1

@ networksetup -getdnsservers
1.1.1.1
8.8.8.8

@ networksetup -setdnsservers
! Sets which servers look up names for this connection.

@ networksetup -getairportnetwork
Current Wi-Fi Network: HomeNet

@ networksetup -setairportpower
! Turns Wi-Fi on or off.

@ networksetup -getairportpower
Wi-Fi Power (en0): On

@ networksetup -setairportnetwork
! Joins the Wi-Fi network.

@ networksetup -listpreferredwirelessnetworks
Preferred networks on en0:
        HomeNet
        Office
        Cafe Guest

@ networksetup -getmacaddress
Ethernet Address: a4:83:e7:5b:22:19 (Device: en0)

@ networksetup -getwebproxy
Enabled: No
Server:
Port: 0

@ networksetup
! Changes the network settings. Often needs sudo.

@ nmap
Starting Nmap 7.95
Nmap scan report for 192.168.1.1
Host is up (0.0021s latency).
PORT    STATE SERVICE
22/tcp  open  ssh
80/tcp  open  http
443/tcp open  https
Nmap done: 1 IP address (1 host up) scanned in 0.84 seconds

@ nmap -sn
Nmap scan report for 192.168.1.1
Host is up (0.0021s latency).
Nmap scan report for 192.168.1.20
Host is up.
Nmap scan report for 192.168.1.34
Host is up (0.012s latency).
Nmap done: 256 IP addresses (3 hosts up) scanned in 2.41 seconds

@ nmap -sV
PORT    STATE SERVICE VERSION
22/tcp  open  ssh     OpenSSH 9.8
80/tcp  open  http    nginx 1.27.2

@ nmap -O
Device type: general purpose
Running: Linux 5.X|6.X
OS details: Linux 5.15 - 6.8

@ npm init
Wrote to /Users/you/projects/atlas/package.json

@ npm install
added 128 packages, and audited 129 packages in 3s
found 0 vulnerabilities

@ npm uninstall
removed 3 packages in 612ms

@ npm update
changed 4 packages in 1s

@ npm run
> atlas@1.0.0 build
> tsc -p .

@ npm test
> atlas@1.0.0 test
> node --test

# pass 12
# fail 0

@ npm start
> atlas@1.0.0 start
> node server.js

listening on port 3000

@ npm list
atlas@1.0.0 /Users/you/projects/atlas
├── express@5.0.1
└── zod@3.23.8

@ npm outdated
Package  Current  Wanted  Latest  Location
express    5.0.0   5.0.1   5.0.1  node_modules/express

@ npm audit
found 0 vulnerabilities

@ npm view
express@5.0.1 | MIT | deps: 31 | versions: 285
Fast, unopinionated, minimalist web framework

@ npm search
NAME      DESCRIPTION                 VERSION
zod       TypeScript-first schema     3.23.8

@ npm publish
+ atlas@1.0.0

@ npm version
v1.0.1

@ npm ci
added 128 packages in 2s

@ npm cache clean
! Empties npm's download cache.

@ npm config
registry = "https://registry.npmjs.org/"

@ npm link
added 1 package in 210ms

@ open
! Opens it in the app macOS would use if you double-clicked it. Nothing prints.

@ ping
PING example.com (93.184.216.34): 56 data bytes
64 bytes from 93.184.216.34: icmp_seq=0 ttl=56 time=11.214 ms
64 bytes from 93.184.216.34: icmp_seq=1 ttl=56 time=10.982 ms
64 bytes from 93.184.216.34: icmp_seq=2 ttl=56 time=11.420 ms
--- example.com ping statistics ---
3 packets transmitted, 3 packets received, 0.0% packet loss

@ plutil -p
{
  "CFBundleIdentifier" => "com.example.atlas"
  "CFBundleName" => "Atlas"
  "CFBundleVersion" => "42"
}

@ plutil -lint
Info.plist: OK

@ plutil -convert
! Rewrites the file in the other format. Nothing prints.

@ plutil -extract
Atlas

@ plutil -replace
! Changes the value in the file. Nothing prints.

@ plutil -insert
! Adds the key to the file. Nothing prints.

@ plutil -remove
! Deletes the key from the file. Nothing prints.

@ plutil
Info.plist: OK

@ pmset -g
System-wide power settings:
Currently in use:
 sleep                1
 displaysleep         10
 disksleep            10
 lowpowermode         0

@ pmset -g batt
Now drawing from 'Battery Power'
 -InternalBattery-0 (id=12345)	82%; discharging; 5:12 remaining present: true

@ pmset -g sched
Scheduled power events:
 [0]  wakepoweron at 12/04/26 07:00:00

@ pmset -g assertions
Assertion status system-wide:
   PreventUserIdleSystemSleep     1
   PreventUserIdleDisplaySleep    0

@ pmset -g log
2026-12-03 07:02:11 Wake from Deep Idle [CDNVA] : due to lid open

@ pmset
! Changes a power setting. Needs sudo.

@ ps
  PID TTY           TIME CMD
 5120 ttys001    0:00.42 -zsh
 4213 ttys001    0:12.80 node server.js

@ ps aux
USER   PID  %CPU %MEM COMMAND
you    312   4.2  3.1 /Applications/Safari.app/Contents/MacOS/Safari
you    388   0.3  0.9 /System/Library/CoreServices/Finder.app/Contents/MacOS/Finder
you    402   0.1  0.4 /System/Library/CoreServices/Dock.app/Contents/MacOS/Dock
you   4213  12.1  1.8 node server.js
you   4388   0.0  0.3 python3 -m http.server 8000
you   5120   0.0  0.1 -zsh
ana   6001   0.1  0.2 vim report.txt

@ ps -ax
  PID TTY           TIME CMD
  312 ??        4:12.10 /Applications/Safari.app/Contents/MacOS/Safari
  388 ??        0:30.02 /System/Library/CoreServices/Finder.app/Contents/MacOS/Finder
 4213 ttys001   0:12.80 node server.js
 4388 ttys002   0:00.20 python3 -m http.server 8000
 5120 ttys001   0:00.42 -zsh

@ ps -ef
  UID   PID  PPID   C STIME   TTY           TIME CMD
  501   312     1   0  9:02AM ??         4:12.10 Safari
  501  4213  5120   0  9:12AM ttys001    0:12.80 node server.js

@ ps -p
  PID TTY           TIME CMD
 4213 ttys001    0:12.80 node server.js

@ ps -u
USER   PID  %CPU %MEM COMMAND
ana   6001   0.1  0.2 vim report.txt

@ route get
   route to: default
destination: default
    gateway: 192.168.1.1
  interface: en0

@ route -n get
   route to: default
    gateway: 192.168.1.1
  interface: en0

@ route add
add net 10.0.0.0: gateway 192.168.1.1

@ route delete
delete net 10.0.0.0

@ route flush
default              192.168.1.1          done

@ route monitor
got message of size 168
RTM_ADD: Add Route

@ route
! Changes where network traffic is sent. Needs sudo.

@ rsync
sending incremental file list
notes.txt
data.csv
sent 812 bytes  received 54 bytes  total size is 640

@ rsync -n
sending incremental file list
notes.txt
data.csv
sent 112 bytes  received 24 bytes  total size is 640 (DRY RUN)

@ say
! Speaks the words aloud through the speakers. Nothing prints.

@ say -v ?
Alex                en_US    # Most people recognise me by my voice.
Daniel              en_GB    # Hello! My name is Daniel.
Joana               pt_PT    # Olá! Chamo-me Joana.

@ scp
notes.txt                                    100%   68     4.1KB/s   00:00

@ screencapture
! Takes a picture of the screen and saves it. Nothing prints.

@ scutil --get
Atlas-Mac

@ scutil --set
! Renames the Mac. Needs sudo.

@ scutil --dns
resolver #1
  nameserver[0] : 192.168.1.1
  if_index : 14 (en0)

@ scutil --proxy
<dictionary> {
  HTTPEnable : 0
  HTTPSEnable : 0
}

@ scutil -r
Reachable

@ scutil --nc list
Available network connection services:
* (Disconnected)   "Office VPN"

@ scutil --nc
Connected

@ scutil
! Opens a prompt for reading the system's live configuration.

@ sips -g
/Users/you/pictures/1.jpg
  pixelWidth: 4032
  pixelHeight: 3024
  format: jpeg

@ sips
/Users/you/pictures/1.jpg
  /Users/you/pictures/1-small.jpg

@ softwareupdate -l
Software Update Tool
Finding available software
* Label: macOS Update 26.2-25C56
	Title: macOS Update, Version: 26.2, Size: 2418MB, Recommended: YES

@ softwareupdate -i
Downloading macOS Update
Installing macOS Update
Done.

@ softwareupdate -d
Downloading macOS Update
Downloaded macOS Update

@ softwareupdate --list-full-installers
* Title: macOS Tahoe, Version: 26.2, Size: 15812MB

@ softwareupdate --fetch-full-installer
Scanning for 26.2 installer
Install finished successfully

@ softwareupdate --install-rosetta
Install of Rosetta 2 finished successfully

@ softwareupdate --schedule
Automatic checking for updates is turned on

@ ssh
Last login: Thu Dec  3 08:55:12 2026 from 192.168.1.20
ana@server:~$

@ ssh -L
! Forwards a port on this Mac through the server, until you disconnect.

@ ssh -R
! Forwards a port on the server back to this Mac, until you disconnect.

@ ssh -D
! Starts a proxy on this Mac that sends traffic through the server.

@ ssh -V
OpenSSH_9.9p2, LibreSSL 3.3.6

@ ssh-keygen
Generating public/private ed25519 key pair.
Your identification has been saved in /Users/you/.ssh/id_ed25519
Your public key has been saved in /Users/you/.ssh/id_ed25519.pub
The key fingerprint is:
SHA256:Zk1d0Qm4x8rYt2uVb6nC3sEaHfJ9LpWgXo5iKe7MyN0 you@Atlas-Mac

@ ssh-keygen -l
256 SHA256:Zk1d0Qm4x8rYt2uVb6nC3sEaHfJ9LpWgXo5iKe7MyN0 you@Atlas-Mac (ED25519)

@ ssh-keygen -y
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIExampleExampleExampleExample you@Atlas-Mac

@ ssh-keygen -R
# Host server found: line 4
/Users/you/.ssh/known_hosts updated.

@ ssh-keygen -p
Your identification has been saved with the new passphrase.

@ swift build
Compiling Atlas main.swift
Build complete! (2.14s)

@ swift run
Build complete! (0.12s)
atlas

@ swift test
Test Suite 'All tests' passed
	 Executed 12 tests, with 0 failures

@ swift package
Creating executable package: atlas

@ swift --version
Apple Swift version 6.2

@ swift
atlas

@ tmutil listbackups
/Volumes/BACKUP/Backups.backupdb/Atlas-Mac/2026-12-02-090000
/Volumes/BACKUP/Backups.backupdb/Atlas-Mac/2026-12-03-090000

@ tmutil latestbackup
/Volumes/BACKUP/Backups.backupdb/Atlas-Mac/2026-12-03-090000

@ tmutil startbackup
! Starts a Time Machine backup now.

@ tmutil stopbackup
! Stops the backup that is running.

@ tmutil destinationinfo
Name          : BACKUP
Kind          : Local
Mount Point   : /Volumes/BACKUP

@ tmutil listlocalsnapshots
Snapshots for disk /:
com.apple.TimeMachine.2026-12-03-080000.local

@ tmutil localsnapshot
Created local snapshot with date: 2026-12-03-093000

@ tmutil deletelocalsnapshots
Deleted local snapshot '2026-12-03-080000'

@ tmutil addexclusion
! Leaves this folder out of backups from now on.

@ tmutil removeexclusion
! Includes this folder in backups again.

@ tmutil isexcluded
[Excluded]    /Users/you/projects/atlas/build

@ tmutil compare
-------------------------------------
Added:         12.4K
Removed:       0B

@ tmutil restore
Total copied: 48.0 KB (49152 bytes)

@ tmutil enable
! Turns automatic backups on. Needs sudo.

@ tmutil disable
! Turns automatic backups off. Needs sudo.

@ tmux ls
main: 3 windows (created Thu Dec  3 08:55:00 2026) (attached)
build: 1 windows (created Thu Dec  3 09:10:00 2026)

@ tmux new
[main] 0:zsh*                                          "Atlas-Mac" 09:30 03-Dec-26

@ tmux attach
[main] 0:zsh* 1:vim- 2:logs                            "Atlas-Mac" 09:30 03-Dec-26

@ tmux
! Changes the tmux session. Nothing prints.

@ traceroute
traceroute to example.com (93.184.216.34), 64 hops max, 40 byte packets
 1  192.168.1.1 (192.168.1.1)  2.114 ms  1.982 ms  2.007 ms
 2  10.20.0.1 (10.20.0.1)  8.410 ms  8.102 ms  8.366 ms
 3  93.184.216.34 (93.184.216.34)  11.204 ms  10.988 ms  11.310 ms

@ tshark
    1   0.000000 192.168.1.20 → 93.184.216.34 TCP 78 52110 → 443 [SYN]
    2   0.011214 93.184.216.34 → 192.168.1.20 TCP 74 443 → 52110 [SYN, ACK]
    3   0.011320 192.168.1.20 → 93.184.216.34 TCP 66 52110 → 443 [ACK]

@ tshark -D
1. en0 (Wi-Fi)
2. lo0 (Loopback)

@ which
/usr/bin/git

@ which -a
/opt/homebrew/bin/git
/usr/bin/git

@ wireshark
! Opens the Wireshark window.

@ wireshark -D
1. en0 (Wi-Fi)
2. lo0 (Loopback)

@ xattr
com.apple.quarantine
com.apple.metadata:kMDItemWhereFroms

@ xattr -l
com.apple.quarantine: 0083;674d8a10;Safari;
com.apple.metadata:kMDItemWhereFroms: https://example.com/app.zip

@ xattr -d
! Removes that attribute. Nothing prints.

@ xattr -c
! Removes every extended attribute. Nothing prints.

@ xattr -cr
! Removes every extended attribute in the folder. Nothing prints.

@ xattr -p
0083;674d8a10;Safari;

@ xattr -w
! Sets the attribute. Nothing prints.
@ brew autoremove
==> Autoremoving 2 unneeded formulae:
libyaml
readline

@ docker container prune
Deleted Containers:
c91d44e7f002
Total reclaimed space: 12.1MB

@ docker image prune
Deleted Images:
untagged: alpine:latest
Total reclaimed space: 8.3MB

@ hdiutil checksum
SHA256 (backup.dmg) = 9f2c4e1a7b8d3056c1e4f9a2b7d8e3c5a1f6b4d2e9c8a7f5b3d1e6c4a2f8b9d0

@ launchctl print-disabled
disabled services = {
	"com.example.backup" => disabled
}

@ launchctl error
No such file or directory

@ npm ls
atlas@1.0.0 /Users/you/projects/atlas
├── express@5.0.1
└── zod@3.23.8

@ softwareupdate -ia
Installing all available updates
Done.

@ softwareupdate -ir
Installing recommended updates
Done.

@ softwareupdate -iaR
Installing all available updates
Restarting...

@ tmutil thinlocalsnapshots
Thinned local snapshots:
2026-12-03-080000

@ lsof -ti
4213

@ netstat -an
tcp4       0      0  *.3000                 *.*                    LISTEN
tcp4       0      0  *.8080                 *.*                    LISTEN

@ tee
! Writes what is piped in to the file, here with the rights sudo gives.

@ chown -R
! Gives the folder and everything in it to that user. Nothing prints.

@ killall -HUP
! Tells the program to reload its settings. Nothing prints.

@ ls -R
.:
build.sh  data.csv  names.txt  notes.txt  photos  readme.md  src

./photos:
beach.jpg  city.jpg

./src:
main.swift  parser.swift  tests  ui

@ ls -d
photos/ src/

@ diff -r
diff -r old/notes.txt new/notes.txt
2c2
< call the bank
---
> call the bank tomorrow
Only in new: todo.txt

@ diff -y
buy milk                                buy milk
call the bank                         | call the bank tomorrow
                                      > book flights

@ stat
16777232 8412331 -rw-r--r-- 1 you staff 0 68 "Dec  3 08:55:12 2026" "Dec  3 08:55:00 2026" "Dec  3 08:55:00 2026" "Nov 20 10:00:00 2026" 4096 8 0 notes.txt

@ stat -x
  File: "notes.txt"
  Size: 68           FileType: Regular File
  Mode: (0644/-rw-r--r--)         Uid: (  501/     you)  Gid: (   20/   staff)
Modify: Thu Dec  3 08:55:00 2026

@ stat -l
-rw-r--r-- 1 you staff 68 Dec  3 08:55:00 2026 notes.txt

@ stat -f %Lp
644

@ stat -f %m
1796288100

@ stat -f %Sm -t
2026-12-03 08:55:00

@ cat -s
buy milk

call the bank

@ cat -et
buy milk$
call^Ithe bank$

@ cat
buy milk
call the bank
book flights for March

@ find
./notes.txt
./src/main.swift

@ tr
THE QUICK BROWN FOX

@ tr -cs
The
quick
brown
fox

@ tr -cd
Only the printable characters are left

@ zip -u
updating: notes.txt (deflated 21%)

@ zip -d
deleting: notes.txt
"""#
}
