import Foundation

/// Example output for particular flags, one block for each combination the Command Center's
/// own examples use. All of it is made up: nothing here was captured from a real run.
extension CommandSamples {
    static let flagText = #"""
@ afconvert -f -d
! Writes a new audio file, with the file type given after -f and the audio format given after -d. The original stays as it is.

@ afconvert -f -d -b
! Writes a new audio file in the type and format you gave, at the bit rate after -b, in bits a second. A higher rate gives better sound and a bigger file.

@ say -o
! Saves the speech to the audio file named after -o instead of playing it.

@ afplay -v
! Plays the file at the volume given after -v: 1 is normal, smaller numbers are quieter and larger ones louder.

@ afplay -t
! Plays only as many seconds as you give after -t, then stops.

@ afplay -r
! Plays at the speed given after -r: 1 is normal, 2 is twice as fast and 0.5 is half as fast.

@ alias -s
! With suffix=command, typing a file name that ends in .suffix then runs the command on that file. Without =command, it only shows the suffix aliases already set.

@ arch -arm64
! Runs the command using the Apple silicon version of the program.
(whatever the command prints)

@ arp -an
? (192.168.1.1) at 3c:37:86:1a:9f:1 on en0 ifscope [ethernet]
? (192.168.1.34) at f0:18:98:44:2b:c7 on en0 ifscope [ethernet]
? (192.168.1.255) at ff:ff:ff:ff:ff:ff on en0 ifscope [ethernet]

@ arp -a -i
router.lan (192.168.1.1) at 3c:37:86:1a:9f:1 on en0 ifscope [ethernet]
printer.lan (192.168.1.34) at f0:18:98:44:2b:c7 on en0 ifscope [ethernet]

@ arp -a -l
Neighbor                Linklayer Address Expire(O) Expire(I)          Netif Refs Prbs
192.168.1.1             3c:37:86:1a:9f:1  14m2s     14m2s                en0    1
192.168.1.34            f0:18:98:44:2b:c7 8m41s     8m41s                en0    1

@ arp -a -d
! Forgets every address it has learned; they are looked up again when needed.
192.168.1.1 (192.168.1.1) deleted
192.168.1.34 (192.168.1.34) deleted

@ arp -s
! Adds a fixed entry: that host is always reached at the hardware address you gave.

@ arp -S
! Replaces any entry for that host with the hardware address you gave.

@ launchctl load -w
! Loads the service and marks it enabled, so it stays on after a restart. It starts at once only if it is set to run straight away; otherwise it waits for its schedule or trigger.

@ brew install --cask
==> Downloading https://example.com/Rectangle0.84.dmg
==> Installing Cask rectangle
==> Moving App 'Rectangle.app' to '/Applications/Rectangle.app'
🍺  rectangle was successfully installed!

@ brew deps --tree
wget
├── libidn2
│   ├── libunistring
│   └── gettext
└── openssl@3
    └── ca-certificates

@ brew list --formula
git
jq
node
openssl@3
wget

@ bzip2 -k
! Keeps the file you start with: writes a compressed .bz2 copy beside it, or with -d unpacks a copy beside the .bz2. Prints nothing.

@ bzip2 -d
! Unpacks the .bz2 back to the original file and removes the .bz2.

@ caffeinate -t
! Keeps the Mac awake for as many seconds as you give after -t, then lets it sleep again.

@ caffeinate -i
! Keeps the Mac from idle sleep while the command you give runs or, with no command, until you press Control-C.

@ caffeinate -w
! Keeps the Mac awake until the process whose number follows -w ends.

@ caffeinate -d
! Keeps the screen on while the command you give runs or, with no command, until you press Control-C.

@ caffeinate -u -t
! Wakes the display as if you had touched the keyboard, and keeps it on for as many seconds as you give after -t.

@ cargo build --release
   Compiling atlas v0.1.0 (/Users/you/projects/atlas)
    Finished `release` profile [optimized] target(s) in 14.82s

@ cargo doc --open
 Documenting atlas v0.1.0 (/Users/you/projects/atlas)
    Finished `dev` profile target(s) in 3.10s
     Opening /Users/you/projects/atlas/target/doc/atlas/index.html

@ chflags -R
! Sets or clears the flag you name on the folder and everything inside it: uchg locks and nouchg unlocks, hidden hides and nohidden shows. Prints nothing.

@ chsh -s
! Makes the shell named after -s your shell for new Terminal windows.
Changing shell for you.

@ clang -o
! Compiles the code and writes the result to the file named after -o. It does not run it, and prints nothing when there are no problems.

@ clang -Wall -Wextra -o
main.c:5:9: warning: unused variable 'total' [-Wunused-variable]
    5 |     int total = 0;
      |         ^~~~~
1 warning generated.

@ clang -g -O0 -o
! Builds with debugging information and no optimising, so lldb can step line by line.

@ clang -g -fsanitize=address -o
! Builds a program that stops and reports the line when it touches memory it should not.

@ clang -arch -o
! Builds the program for each processor named after -arch. Naming both arm64 and x86_64 makes one program that runs on Apple silicon and Intel Macs.

@ cmp -n
file1 file2 differ: char 18, line 2

@ codesign -dv --verbose=4
Executable=/Applications/Safari.app/Contents/MacOS/Safari
Identifier=com.apple.Safari
Format=app bundle with Mach-O universal (x86_64 arm64e)
CodeDirectory v=20400 size=768 flags=0x2000(library-validation)
Authority=Software Signing
Authority=Apple Code Signing Certification Authority
Authority=Apple Root CA
TeamIdentifier=not set

@ codesign --verify --deep --strict
! Prints nothing when the app and everything inside it is signed and unchanged.

@ codesign -d --entitlements
Executable=/Users/you/MyApp.app/Contents/MacOS/MyApp
[Dict]
	[Key] com.apple.security.app-sandbox
	[Value]
		[Bool] true
	[Key] com.apple.security.network.client
	[Value]
		[Bool] true

@ codesign --force --deep -s
MyApp.app: replacing existing signature

@ codesign --force --options --timestamp -s
MyApp.app: replacing existing signature

@ crontab -e
! Opens your scheduled jobs in an editor. Saving installs them.
crontab: installing new crontab

@ curl -L
<!doctype html>
<html>
<head><title>Example Domain</title></head>
<body><h1>Example Domain</h1></body>
</html>

@ curl -o -s -w
! Prints only what the text after -w asks for, once the transfer ends. Shown here for %{http_code}, the status number.
200

@ curl -X POST -H -d
{"id": 42, "status": "created"}

@ curl -H
{"user": "you", "plan": "free", "projects": 3}

@ curl -F
{"uploaded": "report.pdf", "bytes": 49152}

@ curl -O -C
** Resuming transfer from byte position 1048576
  % Total    % Received % Xferd  Average Speed   Time    Time     Time  Current
100 2048k  100 2048k    0     0  5120k      0 --:--:-- --:--:-- --:--:-- 5120k

@ curl -fsSL
#!/bin/sh
echo "Installing atlas…"

@ curl -sL
! Downloads quietly, following redirects. What arrives is printed, or goes to the file or command after it, such as tar to unpack an archive.
<!doctype html>
<html>
<head><title>Example Domain</title></head>
<body><h1>Example Domain</h1></body>
</html>

@ date -Iseconds
2026-12-10T09:14:02+00:00

@ date -r
Tue Nov 14 22:13:20 UTC 2023

@ date +%Y-%m-%d -v-7d
2026-12-03

@ date -v-1d -v1d -v+1m
! The -v steps run left to right. Shown for -v1d -v+1m -v-1d, the last day of this month; another order gives another date.
Thu Dec 31 09:14:02 UTC 2026

@ date +%s -j -f
1706692442

@ defaults write -bool
! Saves the setting as the true or false value you gave. Prints nothing.

@ defaults write -string
! Saves the setting as text. Prints nothing.

@ defaults write -int
! Saves the setting as the whole number you gave. Prints nothing.

@ defaults read -g
! Reads the system-wide settings: the one you name, or all of them if you name none. Shown here for AppleInterfaceStyle.
Dark

@ df -hl
Filesystem        Size    Used   Avail Capacity iused ifree %iused  Mounted on
/dev/disk3s1s1   460Gi    10Gi   212Gi     5%    404k  2.2G    0%   /
/dev/disk3s5     460Gi   231Gi   212Gi    53%    1.9M  2.2G    0%   /System/Volumes/Data

@ df -i
Filesystem     512-blocks      Used Available Capacity iused      ifree %iused  Mounted on
/dev/disk3s1s1  965595304  20971520 444596224     5%  404167 2222981120    0%   /
/dev/disk3s5    965595304 484442112 444596224    53% 1904213 2222981120    0%   /System/Volumes/Data

@ dirs -c
! Empties the list of folders saved by pushd.

@ ditto -V
>>> Copying folder
copying file ./notes.txt ...
71 bytes for ./notes.txt
copying file ./report.pdf ...
49152 bytes for ./report.pdf

@ ditto -c -k --sequesterRsrc --keepParent
! Writes a zip file that holds the folder itself, with Mac extras tucked in __MACOSX.

@ ditto -x -k
! Unzips the zip file into the folder you named.

@ ditto -c -k --keepParent
! Writes a zip file that holds the folder or app itself, not just what is inside it. This is how an app is usually packed for notarising.

@ docker run -it --rm
/ # ls
bin    dev    etc    home   lib    proc   root   tmp    usr    var
/ # exit

@ docker run -d -p --name
7d3f9a1c2b4e8f6a0c5d9e2b1a7f4c3d8e6b0a9f2c1d5e7b4a3f6c8d0e2b1a9f

@ docker run --rm -v -w
! Runs the command in a throwaway container that can see the folder shared by -v, starting in the folder named after -w.
(whatever the command prints)

@ docker exec -it
/ # ps
PID   USER     TIME  COMMAND
    1 root      0:00 nginx: master process
   42 root      0:00 sh

@ docker logs -f
2026-12-10 09:10:11 Server listening on port 80
2026-12-10 09:14:02 GET / 200 3ms
! Keeps printing new lines until you press Control-C.

@ docker build -t
[+] Building 12.4s (8/8) FINISHED
 => [1/4] FROM docker.io/library/node:22-alpine
 => [4/4] RUN npm ci
 => naming to docker.io/library/atlas:latest

@ docker compose up -d
[+] Running 3/3
 ✔ Network atlas_default  Created
 ✔ Container atlas-db-1   Started
 ✔ Container atlas-web-1  Started

@ docker compose logs -f
db-1   | database system is ready to accept connections
web-1  | Server listening on port 3000
web-1  | GET / 200 3ms

@ docker ps -aq -f
9f8e7d6c5b4a
1a2b3c4d5e6f

@ dscacheutil -q host -a
name: example.com
ip_address: 93.184.215.14

@ dscacheutil -q user -a
name: you
password: ********
uid: 501
gid: 20
dir: /Users/you
shell: /bin/zsh
gecos: You

@ dscacheutil -q -a
! Prints the matching entry, one field to a line. The fields depend on the category after -q; a service is shown here.
name: https
protocol: tcp
port: 443

@ dscacheutil -configuration
DirectoryService Cache search policy:
    /Local/Default

@ dscacheutil -cachedump
Statistics
    Hits   Misses
    1842      311

@ dscacheutil -cachedump -entries
! Lists what the cache holds, entry by entry; a category after -entries shows only that kind. Host entries are shown here.
category: host
    name: example.com    ip_address: 93.184.215.14    ttl: 3120
    name: router.lan     ip_address: 192.168.1.1      ttl: 58

@ dseditgroup -o checkmember -m
yes you is a member of admin

@ dseditgroup -o
! Creates, changes or deletes the group, as named after -o. Deleting asks you to confirm first unless you add -q.

@ dseditgroup -o -a -t
! Adds the user to the group. Prints nothing.

@ dseditgroup -o -d -t
! Removes the user from the group. Prints nothing.

@ file -z
archive.gz: ASCII text (gzip compressed data, was "notes.txt", from Unix)

@ fold -s -w
! Wraps long lines at the last space that fits within the width given after -w. Shown here for 60.
The quick brown fox jumps over the lazy dog, and then the
dog gets up and chases the fox all the way back to the
farm.

@ fold -w 1
h
e
l
l
o

@ fs_usage -w -f
! Keeps printing only the kind of activity named after -f until you press Control-C. One line each of filesys, exec and network is shown here.
09:14:02.118214  open        (R_____)  /Users/you/Library/Safari/History.db     0.000021   Safari
09:14:02.204117  posix_spawn           /bin/ls                                  0.000412   zsh
09:14:02.311902  connect               F=5                                      0.000087   curl

@ fs_usage -w -f -t
! Prints the kind of activity named after -f (file activity is shown here) and stops by itself after as many seconds as you give after -t.
09:14:02.118214  open        (R_____)  /Users/you/projects/atlas/notes.txt      0.000021   vim
09:14:02.220117  getattrlist           /Applications/Safari.app                 0.000012   Finder

@ fs_usage -f
! Keeps printing only the kind of activity named after -f until you press Control-C. Network calls are shown here.
09:14:02.118214  connect            F=5      0.000087   curl
09:14:02.136882  recvfrom           F=5   B=0x4f0   0.018431   curl

@ fsck_apfs -n
** Checking the container superblock.
** Checking the object map.
** Checking the fsroot tree.
** The volume /dev/disk2s1 appears to be OK.

@ fsck_apfs -q
! A quick check that only reports whether the volume was cleanly unmounted.
/dev/disk2s1: clean

@ fsck_apfs -n -l
! Checks the volume while it is in use, changing nothing.
** The volume /dev/disk1s1 appears to be OK.

@ git clone --depth
! Downloads only as much recent history as the number after --depth: 1 means just the newest commit.
Cloning into 'atlas'...
remote: Counting objects: 48, done.
Receiving objects: 100% (48/48), 112.40 KiB | 2.1 MiB/s, done.

@ git diff --staged
diff --git a/readme.md b/readme.md
--- a/readme.md
+++ b/readme.md
@@ -1,2 +1,3 @@
 # Atlas
 A small web service.
+Run it with `npm start`.

@ git add -A
! Stages every change, including new and deleted files. Prints nothing.

@ git commit -m
[main 4e1b9c2] Add run instructions
 1 file changed, 1 insertion(+)

@ git commit -am
[main 7c02d51] Fix order total
 2 files changed, 8 insertions(+), 3 deletions(-)

@ git commit --amend
! Opens the last commit message in your editor, then replaces that commit.
[main 91ab3f0] Add run instructions
 1 file changed, 2 insertions(+)

@ git commit --amend --no-edit
! Adds the staged changes to the last commit, keeping its message.
[main 91ab3f0] Add run instructions
 1 file changed, 2 insertions(+)

@ git fetch --all --prune
Fetching origin
From github.com:you/atlas
 - [deleted]         (none)     -> origin/old-login
   4e1b9c2..91ab3f0  main       -> origin/main

@ git pull --rebase
remote: Counting objects: 5, done.
Successfully rebased and updated refs/heads/main.

@ git push -u
To github.com:you/atlas.git
 * [new branch]      feature/login -> feature/login
branch 'feature/login' set up to track 'origin/feature/login'.

@ git push --force-with-lease
To github.com:you/atlas.git
 + 4e1b9c2...91ab3f0 main -> main (forced update)

@ git reset --soft
! Moves the branch back to the commit you name and keeps the changes from the undone commits staged. Prints nothing.

@ git reset --hard
! Throws away all uncommitted changes to tracked files. If you name a commit, the branch also moves to it, and any commits not in it drop off the branch.
HEAD is now at 4e1b9c2 Add order history

@ git restore --source
! Puts the file back to how it was in that commit. Prints nothing.

@ git clean -fd --dry-run
! Only lists what would be removed. Nothing is deleted.
Would remove build/
Would remove debug.log

@ git log --oneline --graph --decorate --all
* 91ab3f0 (HEAD -> main, origin/main) Add run instructions
| * 5d8e2aa (feature/login) Add login form
|/
* 4e1b9c2 Add order history
* 02c7f19 First commit

@ git log -p
commit 91ab3f0c4d2e (HEAD -> main)
Author: You <you@example.com>

    Add run instructions

diff --git a/readme.md b/readme.md
@@ -1,2 +1,3 @@
 A small web service.
+Run it with `npm start`.

@ git log -S
commit 4e1b9c2a7f31
Author: Ana <ana@example.com>

    Add order history

@ git rebase -i
! Opens a list of the commits made after the one you name in your editor, to reorder, squash or drop. Three are shown here.
pick 02c7f19 Add order model
pick 4e1b9c2 Add order history
pick 91ab3f0 Add run instructions

@ git push --tags
To github.com:you/atlas.git
 * [new tag]         v1.2.0 -> v1.2.0

@ git config --global
! Reads or changes your own Git settings, which apply to every repository you use. Saving or removing a setting prints nothing; --list and --get print what is saved.

@ git log --format=%an
You
Ana
You
Ben
You

@ git branch --merged
  feature/login
* main
  old-header

@ hdiutil attach -readonly
/dev/disk4          	GUID_partition_scheme
/dev/disk4s1        	Apple_HFS          	/Volumes/Atlas

@ hdiutil attach -nobrowse -mountpoint
! Mounts the image at your folder, without showing it in Finder.
/dev/disk4s1        	Apple_HFS          	/Users/you/mnt

@ hdiutil detach -force
! Ejects the volume even if a program still has a file open on it.
"disk4" ejected.

@ hdiutil create -srcfolder -volname
..............................
created: /Users/you/file.dmg

@ hdiutil create -size -fs -volname
! Makes an empty disk image of the size given after -size, formatted with the file system named after -fs.
created: /Users/you/file.dmg

@ hdiutil create -encryption -size -fs -volname
Enter a new password to secure "file.dmg":
Re-enter new password:
created: /Users/you/file.dmg

@ hdiutil convert -format -o
Preparing imaging engine…
Elapsed Time:  1.204s
created: /Users/you/out.dmg

@ hdiutil checksum -type
! Prints the checksum of the disk image, worked out the way named after -type. Shown here for SHA256.
SHA-256 checksum (/Users/you/file.dmg) = 9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08

@ hexdump -C
00000000  42 75 79 20 6d 69 6c 6b  0a 43 61 6c 6c 20 61 6e  |Buy milk.Call an|
00000010  61 0a 53 68 69 70 20 69  74 0a                    |a.Ship it.|
0000001a

@ hexdump -C -n
! Stops after as many bytes as the number after -n. Shown here for 64.
00000000  89 50 4e 47 0d 0a 1a 0a  00 00 00 0d 49 48 44 52  |.PNG........IHDR|
00000010  00 00 04 00 00 00 03 00  08 06 00 00 00 7f 1d 2b  |...............+|
00000020  83 00 00 00 01 73 52 47  42 00 ae ce 1c e9 00 00  |.....sRGB.......|
00000030  00 04 67 41 4d 41 00 00  b1 8f 0b fc 61 05 00 00  |..gAMA......a...|
00000040

@ hexdump -C -s -n
! Skips as many bytes as the number after -s, then shows as many as the number after -n. Shown here for 512 and 64.
00000200  00 00 00 20 66 74 79 70  4d 34 41 20 00 00 00 00  |... ftypM4A ....|
00000210  4d 34 41 20 6d 70 34 32  69 73 6f 6d 00 00 00 00  |M4A mp42isom....|
00000220  00 00 04 1a 6d 6f 6f 76  00 00 00 6c 6d 76 68 64  |....moov...lmvhd|
00000230  00 00 00 00 e2 4a 91 10  e2 4a 91 10 00 00 ac 44  |.....J...J.....D|
00000240

@ hexdump -v -e
! Prints the bytes in the layout described after -e. Shown here for '1/1 "%02x"': two hex digits a byte, run together.
427579206d696c6b0a43616c6c20616e610a536869702069740a

@ history -50
  952  cd ~/projects/atlas
  953  git status
  954  npm test
 …
 1001  history -50

@ host -t
! Looks up only the kind of record named after -t. Shown here for MX, the mail servers.
example.com mail is handled by 10 mail.example.com.
example.com mail is handled by 20 backup.example.com.

@ iconv -f -t
! Converts the text from the encoding after -f to the one after -t and prints it. With > and a file name, it is saved in that file instead.
Buy milk
Call ana
Ship it

@ ifconfig -a
lo0: flags=8049<UP,LOOPBACK,RUNNING,MULTICAST> mtu 16384
	inet 127.0.0.1 netmask 0xff000000
en0: flags=8863<UP,BROADCAST,SMART,RUNNING,SIMPLEX,MULTICAST> mtu 1500
	ether a4:83:e7:2b:10:4c
	inet 192.168.1.20 netmask 0xffffff00 broadcast 192.168.1.255
	status: active
awdl0: flags=8943<UP,BROADCAST,RUNNING,PROMISC> mtu 1484

@ ifconfig -lu
lo0 en0 awdl0 utun0

@ ifconfig -L
en0: flags=8863<UP,BROADCAST,SMART,RUNNING,SIMPLEX,MULTICAST> mtu 1500
	inet6 fe80::1c4b:9aff:fe2e:7d10%en0 prefixlen 64 pltime infty vltime infty scopeid 0xb

@ ifconfig -m
en0: flags=8863<UP,BROADCAST,SMART,RUNNING,SIMPLEX,MULTICAST> mtu 1500
	supported media:
		media autoselect
		media 1000baseT mediaopt full-duplex

@ installer -pkg -target
installer: Package name is Atlas Tools
installer: Installing at base path /
installer: The install was successful.

@ installer -verbose -pkg -target
installer: Package name is Atlas Tools
installer: Preparing for installation…
installer: Writing files… 62%
installer: Running package scripts…
installer: The install was successful.

@ installer -pkginfo -pkg
Atlas Tools
Atlas Tools Command Line Support

@ ioreg -rn
! Shows the entry with the name you give, with its properties and whatever sits under it. Shown here for AppleSmartBattery.
+-o AppleSmartBattery  <class AppleSmartBattery>
    {
      "CurrentCapacity" = 82
      "MaxCapacity" = 100
      "CycleCount" = 214
      "IsCharging" = No
    }

@ ioreg -p IOUSB -w
+-o Root  <class IORegistryEntry>
  +-o AppleT8112USBXHCI@00000000  <class AppleT8112USBXHCI>
    +-o USB Keyboard@00100000  <class IOUSBHostDevice>

@ ioreg -rd1 -c
! Shows each entry of the class named after -c, with its own properties but nothing under it. Shown here for IOPlatformExpertDevice.
+-o Atlas-Mac  <class IOPlatformExpertDevice>
    {
      "model" = <"MacBookPro18,3">
      "IOPlatformSerialNumber" = "C02XK1ABCDEF"
      "IOPlatformUUID" = "1A2B3C4D-0000-1111-2222-333344445555"
    }

@ iostat -w
! A new line each time the number of seconds after -w has passed, until you press Control-C.
              disk0       cpu    load average
    KB/t  tps  MB/s  us sy id   1m   5m   15m
   22.40   48  1.05   6  3 91  1.84 1.71 1.66
   18.10   12  0.21   4  2 94  1.84 1.71 1.66

@ iostat -w -c
! Prints as many lines of figures as the number after -c, then stops. Five are shown here.
              disk0       cpu    load average
    KB/t  tps  MB/s  us sy id   1m   5m   15m
   22.40   48  1.05   6  3 91  1.84 1.71 1.66
   18.10   12  0.21   4  2 94  1.84 1.71 1.66
   64.00    3  0.19   3  2 95  1.77 1.70 1.66
   12.60    9  0.11   5  2 93  1.77 1.70 1.66
   20.20    7  0.14   4  3 93  1.77 1.70 1.66

@ iostat -d -w
              disk0
    KB/t  tps  MB/s
   22.40   48  1.05
   18.10   12  0.21

@ join -t
1,ana,oslo,admin
2,ben,lima,editor

@ join -a
1 ana admin
2 ben editor
3 cy

@ last -n
! Shows no more lines than the number after -n. Five are shown here.
you        ttys001                          Thu Dec 10 08:44   still logged in
you        ttys000                          Thu Dec 10 07:39   still logged in
you        console                          Wed Dec  9 18:02   still logged in
ana        ttys002   192.168.1.34           Tue Dec  8 11:20 - 11:58  (00:38)
reboot time                                 Mon Dec  7 09:00

@ launchctl kickstart -k
! Stops the service if it is running, then starts it again. Prints nothing.

@ less -R
! Shows the output a screen at a time, with its colours. Press q to quit.

@ less -p
! Opens the file at the first line that matches, with matches highlighted.

@ less -N
      1 Buy milk
      2 Call ana
      3 Ship it
! Press q to quit.

@ less -S
2026-12-03 07:31:02 ERROR GET /api/orders 500 upstream timed out after 3000>
! Long lines are cut at the edge; use the arrow keys to scroll sideways.

@ less -i
! Opens the file; searching with / ignores capitals.

@ less -s
! Opens the file with runs of blank lines squeezed into one.

@ less -FRX
Buy milk
Call ana
Ship it
! Short files print and return at once; the text stays on screen.

@ lldb -p
(lldb) process attach --pid 4213
Process 4213 stopped
* thread #1, stop reason = signal SIGSTOP
    frame #0: 0x000000019a2c1234 libsystem_kernel.dylib`kevent + 8
(lldb)

@ lldb -b -o
(lldb) run
Process 7021 stopped
* thread #1, stop reason = EXC_BAD_ACCESS (code=1, address=0x0)
(lldb) bt
  * frame #0: program`total + 24 at main.c:6
    frame #1: program`main + 40 at main.c:12

@ lldb -c
(lldb) target create "./program" --core "core"
Core file '/cores/core.7021' (arm64) was loaded.
(lldb)

@ log show --last
Timestamp               Thread     Type        Process
2026-12-10 08:52:11.204 0x2f41     Default     kernel: wlan0 link up
2026-12-10 08:59:40.118 0x30a2     Error       mDNSResponder: query timed out
2026-12-10 09:13:55.901 0x31c9     Default     Finder: window opened

@ log show --start --end
Timestamp               Thread     Type        Process
2024-01-31 09:00:04.118 0x1a02     Default     launchd: service started
2024-01-31 09:41:17.553 0x1b77     Error       cloudd: network unreachable

@ log show --last --predicate
Timestamp               Thread     Type        Process
2026-12-10 08:31:02.447 0x30a2     Error       Finder: could not open window
2026-12-10 09:13:55.901 0x31c9     Fault       Finder: copy failed
! Only the entries that match your condition are listed.

@ log stream --level --process
Filtering the log data using "process == "Finder""
09:14:02.118 Df Finder[388] window opened
09:14:03.002 Df Finder[388] icon cache refreshed
! Keeps printing that program's messages, at the level you chose, until you press Control-C.

@ log collect --last --output
Archive successfully written to system_logs.logarchive
! Saves the logs from the stretch of time after --last as a .logarchive at the place given after --output.

@ log show --archive
Timestamp               Thread     Type        Process
2026-12-09 22:14:02.118 0x2f41     Fault       kernel: previous shutdown cause: 5

@ log show --last --predicate --style compact
2026-12-10 08:59:40.118 E  mDNSResponder[214] query timed out
2026-12-10 09:02:13.771 E  cloudd[501] network unreachable
2026-12-10 09:07:48.090 E  mDNSResponder[214] query timed out

@ lsof -nP -iTCP -sTCP:LISTEN
COMMAND  PID USER   FD   TYPE             DEVICE SIZE/OFF NODE NAME
node    4213  you   23u  IPv4 0x5e1a2b3c4d5e6f70      0t0  TCP *:3000 (LISTEN)
Python  4388  you    3u  IPv4 0x5e1a2b3c4d5e7a80      0t0  TCP *:8000 (LISTEN)

@ lsof -p
COMMAND  PID USER   FD   TYPE DEVICE SIZE/OFF     NODE NAME
node    4213  you  cwd    DIR   1,17      320  8812341 /Users/you/projects/atlas
node    4213  you  txt    REG   1,17 87654321  8809912 /usr/local/bin/node
node    4213  you   23u  IPv4 0x5e1a      0t0      TCP *:3000 (LISTEN)

@ lsof -u
COMMAND   PID USER   FD   TYPE DEVICE SIZE/OFF    NODE NAME
Safari    312  you  cwd    DIR   1,17      640       2 /
Finder    388  you  cwd    DIR   1,17      640       2 /
node     4213  you  cwd    DIR   1,17      320 8812341 /Users/you/projects/atlas
! Only files opened by that user's programs are listed. The user here is you.

@ lsof -i -n
COMMAND  PID USER   FD   TYPE DEVICE SIZE/OFF NODE NAME
Safari   312  you   41u  IPv4 0x5e19      0t0  TCP 192.168.1.20:52114->93.184.215.14:443 (ESTABLISHED)
node    4213  you   23u  IPv4 0x5e1a      0t0  TCP *:3000 (LISTEN)
Python  4388  you    3u  IPv4 0x5e1b      0t0  TCP *:8000 (LISTEN)
! Ports are shown as numbers, as with -P. Without -P, known ports appear by name, such as https for 443.

@ make -j{{4}}
cc -c main.c -o main.o
cc -c orders.c -o orders.o
cc -c users.c -o users.o
cc -c log.c -o log.o
cc main.o orders.o users.o log.o -o atlas
! Up to 4 files compile at the same time.

@ make -B
cc -c main.c -o main.o
cc -c orders.c -o orders.o
cc main.o orders.o -o atlas
! Rebuilds everything, even files that have not changed.

@ make -C
make: Entering directory '/Users/you/projects/atlas/src'
cc -c main.c -o main.o
make: Leaving directory '/Users/you/projects/atlas/src'

@ make -f
! Reads the rules from the file you named instead of Makefile.
cc -O2 main.c -o atlas

@ make -k
cc -c main.c -o main.o
main.c:6:3: error: use of undeclared identifier 'total'
make: *** [main.o] Error 1
cc -c orders.c -o orders.o
make: Target 'all' not remade because of errors.

@ md5 -s
MD5 ("hello") = 5d41402abc4b2a76b9719d911017c592

@ md5 -c
MD5 (notes.txt) = 9e107d9d372bb6826bd81d3542a419d6
! The file matches the fingerprint you gave. If it did not, [ Failed ] would end the line.

@ mdfind -name
/Users/you/projects/atlas/notes.txt
/Users/you/Documents/meeting notes.pdf

@ mdfind -onlyin
/Users/you/projects/atlas/notes.txt
/Users/you/projects/atlas/readme.md

@ mdimport -t -d2
Imported '/Users/you/projects/atlas/notes.txt' of type 'public.plain-text' with plugIn Text.mdimporter.
37 attributes returned
{
    kMDItemContentType = "public.plain-text";
    kMDItemDisplayName = "notes.txt";
    kMDItemKind = "Plain Text Document";
    …
}
! A test run: shows what would be indexed without saving it.

@ mdimport -A
kMDItemAuthors		Authors		Authors of the item
kMDItemContentType	Content Type	Type of the file
kMDItemPixelWidth	Pixel width	Width of an image in pixels

@ mdls -name kMDItemWhereFroms
kMDItemWhereFroms = (
    "https://example.com/downloads/report.pdf",
    "https://example.com/downloads/"
)

@ mdutil -s -a
/:
	Indexing enabled.
/System/Volumes/Data:
	Indexing enabled.
/Volumes/Backup:
	Indexing disabled.

@ mdutil -i off
/:
	Indexing disabled.
! Turns Spotlight indexing off for that volume.

@ mdutil -d
! Turns indexing off for that volume, so Spotlight cannot search it.
/Volumes/Backup:
	Indexing disabled.

@ mdutil -s -v
/:
	Indexing enabled.
	Scan base time: 2026-12-07 09:00:12 +0000 (259312 seconds ago)

@ mktemp -t
/var/folders/x1/T/myscript.8fK2aQ

@ nano -w
  UW PICO 5.09                    File: notes.txt

Buy milk
Call ana
Ship it

^G Get Help  ^O WriteOut  ^X Exit
! Long lines are not wrapped as you type.

@ nano -v
  UW PICO 5.09                    File: notes.txt (view only)

Buy milk
Call ana
Ship it

^X Exit

@ nc -vz -G
Connection to example.com port 22 [tcp/ssh] succeeded!
! Gives up if nothing answers within the number of seconds after -G.

@ netstat -an -p udp
Active Internet connections (including servers)
Proto Recv-Q Send-Q  Local Address          Foreign Address        (state)
udp4       0      0  *.5353                 *.*
udp6       0      0  *.5353                 *.*
udp4       0      0  *.123                  *.*

@ netstat -an -f unix
Active LOCAL (UNIX) domain sockets
Address          Type   Recv-Q Send-Q            Inode             Conn Addr
a1b2c3d4e5f60718 stream      0      0                0 a1b2c3d4e5f607e0 /var/run/mDNSResponder
a1b2c3d4e5f608a8 stream      0      0 a1b2c3d4e5f60970                0 /tmp/atlas.sock

@ netstat -a -f unix
Active LOCAL (UNIX) domain sockets
Address          Type   Recv-Q Send-Q            Inode             Conn Addr
a1b2c3d4e5f60718 stream      0      0                0 a1b2c3d4e5f607e0 /var/run/mDNSResponder
a1b2c3d4e5f608a8 stream      0      0 a1b2c3d4e5f60970                0 /tmp/atlas.sock

@ netstat -ib
Name  Mtu   Network       Address            Ipkts Ierrs     Ibytes    Opkts Oerrs     Obytes  Coll
lo0   16384 <Link#1>                         41822     0    9123344    41822     0    9123344     0
en0   1500  <Link#11>     a4:83:e7:2b:10:4c 1843201     0 2214038817   903117     0  151223904     0

@ netstat -w -I
            input          (en0)           output
   packets  errs      bytes    packets  errs      bytes colls
       112     0     141203         78     0      11422     0
        96     0     118420         61     0       9018     0
! Adds a line each time the number of seconds after -w goes by, until you press Control-C.

@ netstat -s -p
tcp:
	903117 packets sent
	1843201 packets received
	214 retransmit timeouts
! TCP is shown here; you get the counts for whichever protocol follows -p. TCP counts need sudo: without it they all read 0.

@ netstat -L
Current listen queue sizes (qlen/incqlen/maxqlen)
Listen         Local Address
0/0/128        *.3000
0/0/128        *.8000

@ netstat -m
612/1024 mbufs in use:
	598 mbufs allocated to data
	14 mbufs allocated to packet headers
1536 KB allocated to network (42.1% in use)
0 requests for memory denied

@ nettop -P
                          bytes_in       bytes_out
Safari.312                 14 MiB         1204 KiB
node.4213                 312 KiB           98 KiB
mDNSResponder.214          41 KiB           22 KiB

@ nettop -P -l
time                                 bytes_in       bytes_out
09:14:02.118214 Safari.312             14 MiB        1204 KiB
09:14:02.118214 node.4213             312 KiB          98 KiB
! Prints plain text, as many readings as the number after -l (0 means keep going). One reading is shown.

@ nettop -p
node.4213                                    312 KiB       98 KiB
   tcp4 192.168.1.20:3000<->192.168.1.34:51220    es   312 KiB       98 KiB

@ nettop -m tcp
Safari.312                                    14 MiB     1204 KiB
   tcp4 192.168.1.20:52114<->93.184.215.14:443    es    14 MiB     1204 KiB

@ networkQuality -v
==== SUMMARY ====
Uplink capacity: 38.214 Mbps
Downlink capacity: 412.660 Mbps
Responsiveness: Medium (412 RPM)
Idle Latency: 18.2 milliseconds
Interface: en0
Protocol: HTTP/2

@ networkQuality -s
==== SUMMARY ====
Uplink capacity: 38.214 Mbps
Uplink Responsiveness: Medium (388 RPM)
Downlink capacity: 412.660 Mbps
Downlink Responsiveness: High (1204 RPM)
! Upload and download are tested one after the other.

@ networkQuality -I
==== SUMMARY ====
Uplink capacity: 38.214 Mbps
Downlink capacity: 412.660 Mbps
! Tested only over the interface named after -I.

@ networkQuality -c
{"dl_throughput": 412660000, "ul_throughput": 38214000, "responsiveness": 412, "interface_name": "en0"}

@ networksetup -setdhcp
! Sets that connection to get its address automatically. Prints nothing.

@ networksetup -setcomputername
! Renames this Mac, as others see it on the network. Prints nothing.

@ nice -n
! Runs the command with its priority shifted by the number after -n: a positive number makes it give way to other work; a negative one raises its priority and needs sudo.

@ sudo nice -n
! Runs the command as administrator, with its priority shifted by the number after -n: negative means higher priority than usual, positive means lower.

@ nl -n rz -w
001	Buy milk
002	Call ana
003	Ship it
! Numbers are padded with zeros to the width after -w. A width of 3 is shown.

@ nmap -Pn
Starting Nmap 7.95
Nmap scan report for example.com (93.184.215.14)
Host is up.
PORT    STATE SERVICE
80/tcp  open  http
443/tcp open  https
! Scans without pinging first, so hosts that ignore pings are still checked.

@ nmap -sL
Starting Nmap 7.95
Nmap scan report for 192.168.1.0
Nmap scan report for router.lan (192.168.1.1)
Nmap scan report for 192.168.1.2
 …
Nmap done: 256 IP addresses (0 hosts up) scanned in 1.02 seconds
! Only lists the addresses. Nothing is sent to them.

@ nmap -p-
Starting Nmap 7.95
Nmap scan report for example.com (93.184.215.14)
PORT     STATE SERVICE
22/tcp   open  ssh
80/tcp   open  http
443/tcp  open  https
8443/tcp open  https-alt
Nmap done: 1 IP address (1 host up) scanned in 94.31 seconds

@ nmap -p
Starting Nmap 7.95
Nmap scan report for example.com (93.184.215.14)
PORT    STATE  SERVICE
22/tcp  closed ssh
80/tcp  open   http
443/tcp open   https
! Only the ports listed after -p are scanned. Ports 22, 80 and 443 are shown as the example.

@ nmap -F
Starting Nmap 7.95
Nmap scan report for example.com (93.184.215.14)
Not shown: 97 filtered tcp ports (no-response)
PORT    STATE SERVICE
22/tcp  open  ssh
80/tcp  open  http
443/tcp open  https
Nmap done: 1 IP address (1 host up) scanned in 1.20 seconds

@ nmap -sS
Starting Nmap 7.95
Nmap scan report for example.com (93.184.215.14)
PORT    STATE SERVICE
22/tcp  open  ssh
80/tcp  open  http
443/tcp open  https
! Half-open scan: connections are started but never completed.

@ nmap -sU
Starting Nmap 7.95
Nmap scan report for router.lan (192.168.1.1)
PORT     STATE         SERVICE
53/udp   open          domain
67/udp   open|filtered dhcps
123/udp  open          ntp

@ nmap -A
PORT    STATE SERVICE VERSION
22/tcp  open  ssh     OpenSSH 9.8 (protocol 2.0)
80/tcp  open  http    nginx 1.27.2
|_http-title: Example Domain
Device type: general purpose
Running: Linux 5.X|6.X
TRACEROUTE
HOP RTT     ADDRESS
1   2.10 ms router.lan (192.168.1.1)
2   18.44 ms example.com (93.184.215.14)

@ nmap -sC
PORT    STATE SERVICE
22/tcp  open  ssh
| ssh-hostkey:
|   256 3a:9f:11:c2:7b:40:5e:aa:10:92:6d:33:1f:84:c0:7e (ED25519)
80/tcp  open  http
|_http-title: Example Domain

@ nmap --script vuln
PORT    STATE SERVICE
80/tcp  open  http
| http-csrf: Found 1 form without a CSRF token
|_  Path: http://example.com/login
|_http-dombased-xss: Couldn't find any DOM based XSS.

@ nmap -oA
Starting Nmap 7.95
Nmap scan report for example.com (93.184.215.14)
PORT    STATE SERVICE
80/tcp  open  http
443/tcp open  https
! Also saves the results as basename.nmap, basename.xml and basename.gnmap.

@ nmap --open
Starting Nmap 7.95
Nmap scan report for example.com (93.184.215.14)
PORT    STATE SERVICE
22/tcp  open  ssh
80/tcp  open  http
443/tcp open  https
! Closed and filtered ports are left out.

@ nmap -T4
Starting Nmap 7.95
Nmap scan report for example.com (93.184.215.14)
PORT    STATE SERVICE
22/tcp  open  ssh
80/tcp  open  http
443/tcp open  https
Nmap done: 1 IP address (1 host up) scanned in 0.41 seconds

@ npm init -y
Wrote to /Users/you/projects/atlas/package.json:
{
  "name": "atlas",
  "version": "1.0.0",
  "main": "index.js"
}

@ npm install -D
added 12 packages in 2s
! Listed under devDependencies in package.json.

@ npm install -g
added 1 package in 1s
! Installed for your whole account, so the command works in any folder.

@ npm ls --depth=0
atlas@1.0.0 /Users/you/projects/atlas
├── express@5.1.0
└── pg@8.13.1

@ nslookup -type=MX
Server:		192.168.1.1
Address:	192.168.1.1#53

Non-authoritative answer:
example.com	mail exchanger = 10 mail.example.com.

@ nvram -xp
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
	<key>SystemAudioVolume</key>
	<data>QA==</data>
</dict>
</plist>

@ od -c
0000000    B   u   y       m   i   l   k  \n   C   a   l   l       a   n
0000020    a  \n   S   h   i   p       i   t  \n
0000032

@ od -A x -t x1
0000000    42  75  79  20  6d  69  6c  6b  0a  43  61  6c  6c  20  61  6e
0000010    61  0a  53  68  69  70  20  69  74  0a
000001a

@ od -N -c
0000000    B   u   y       m   i   l   k  \n   C   a   l   l       a   n
0000020
! Stops after the number of bytes given with -N. 16 are shown here.

@ open -a
! Opens the app you named, with your file in it if you give one.

@ open -R
! Shows the file in a Finder window, selected.

@ open -e
! Opens the file in TextEdit.

@ open -t
! Opens the file in your default text editor.

@ open -n -a
! Starts a second copy of the app, even if it is already running.

@ open -g -a
! Starts the app in the background; this window stays in front.

@ openssl dgst -sha256
SHA256(notes.txt)= 9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08

@ openssl s_client -connect -servername
CONNECTED(00000005)
depth=2 O = Example Trust, CN = Example Root CA
subject=CN = example.com
issuer=O = Example Trust, CN = Example TLS CA
SSL handshake has read 3214 bytes

@ openssl x509 -noout -dates
notBefore=Sep  1 00:00:00 2026 GMT
notAfter=Mar  1 23:59:59 2027 GMT

@ openssl x509 -in -noout -text
Certificate:
    Data:
        Version: 3 (0x2)
        Signature Algorithm: sha256WithRSAEncryption
        Issuer: CN=Example TLS CA
        Validity
            Not After : Mar  1 23:59:59 2027 GMT
        Subject: CN=example.com

@ openssl req -x509 -newkey -nodes -keyout -out -days
Country Name (2 letter code) [AU]:
! Asks a few questions, then writes a new key with no password to the -keyout file, and a certificate valid for the number of days after -days to the -out file.

@ openssl enc -aes-256-cbc -salt -pbkdf2 -in -out
enter AES-256-CBC encryption password:
Verifying - enter AES-256-CBC encryption password:

@ openssl enc -d -aes-256-cbc -pbkdf2 -in -out
enter AES-256-CBC decryption password:
! Writes the readable file back.

@ osascript -e
(the script's result, if it gives one)
! Runs the AppleScript written after -e. What happens depends on the script: it can show a message, change a setting, quit an app or move a file to the Trash.

@ paste -d
apple,1
banana,2
cherry,3
! The character after -d goes between the columns. A comma is shown here.

@ paste -s -d
1+2+3
! Joins all the lines into one, with the character after -d between them. A + is shown here.

@ patch --dry-run -p1
patching file src/main.c
! Only checks that the patch would apply. Nothing is changed.

@ patch -p1
patching file src/main.c

@ patch -R -p1
patching file src/main.c
! Takes the patch back out.

@ perl -pe
name = atlas
port = 8080
! Prints each line after your script has changed it. The file is left alone unless -i is there too: then the file itself is rewritten and nothing prints.

@ perl -i.bak -pe
! Replaces every match in the file itself, keeping the old version as file.bak.

@ perl -ne
2026-12-03 07:31:02 ERROR GET /api/orders 500
2026-12-03 07:35:18 ERROR POST /api/pay 502

@ perl -lane
1843

@ ping -c
PING example.com (93.184.215.14): 56 data bytes
64 bytes from 93.184.215.14: icmp_seq=0 ttl=57 time=18.214 ms
64 bytes from 93.184.215.14: icmp_seq=1 ttl=57 time=17.902 ms
64 bytes from 93.184.215.14: icmp_seq=2 ttl=57 time=19.114 ms
64 bytes from 93.184.215.14: icmp_seq=3 ttl=57 time=18.055 ms

--- example.com ping statistics ---
4 packets transmitted, 4 packets received, 0.0% packet loss
round-trip min/avg/max/stddev = 17.902/18.321/19.114/0.471 ms
! Sends as many pings as the number after -c, then stops. Four are shown here.

@ ping -i
PING example.com (93.184.215.14): 56 data bytes
64 bytes from 93.184.215.14: icmp_seq=0 ttl=57 time=18.214 ms
64 bytes from 93.184.215.14: icmp_seq=1 ttl=57 time=17.902 ms
! Sends one ping each time the number of seconds after -i goes by, until you press Control-C.

@ ping -c -t
PING example.com (93.184.215.14): 56 data bytes
64 bytes from 93.184.215.14: icmp_seq=0 ttl=57 time=18.214 ms

--- example.com ping statistics ---
1 packets transmitted, 1 packets received, 0.0% packet loss
round-trip min/avg/max/stddev = 18.214/18.214/18.214/0.000 ms
! Stops after the number of pings after -c, or when the seconds after -t run out. One ping is shown here.

@ ping -c -q
PING example.com (93.184.215.14): 56 data bytes

--- example.com ping statistics ---
4 packets transmitted, 4 packets received, 0.0% packet loss
round-trip min/avg/max/stddev = 17.902/18.321/19.114/0.471 ms
! Prints only the summary, after as many pings as the number after -c. Four are shown here.

@ plutil -convert -r -o
{
  "Name" : "Atlas",
  "Version" : "1.0"
}
! With -o - the converted copy prints, in the format after -convert (JSON is shown). With a file name after -o it is saved there and nothing prints. The original is not changed.

@ plutil -extract -o
1.4.2
! Only the value of that key, shown here as raw prints it. xml1 or json wrap it in that format, and a file name after -o saves it there instead.

@ plutil -type
string

@ plutil -insert -string
! Adds the key with that text to the file. Prints nothing.

@ plutil -replace -string
! Changes the value of that key. Prints nothing.

@ plutil -create
! Makes a new, empty property list file. Prints nothing.

@ pmset -c
! Changes a power setting used while the Mac is plugged in. For sleep and displaysleep the number is idle minutes, and 0 means never. Prints nothing.

@ pmset -b
! Changes a power setting used while the Mac runs on battery. For sleep and displaysleep the number is idle minutes, and 0 means never. Prints nothing.

@ popd -q
! Goes back to the folder you saved with pushd, without printing the list.

@ ps aux -r
USER   PID  %CPU %MEM      VSZ    RSS   TT  STAT STARTED      TIME COMMAND
you    312  12.4  3.1 41822304 521004   ??  S     8:02AM   4:11.20 Safari
you   4213   6.8  1.2 41200112 201448 s000  R+    8:31AM   1:02.44 node server.js
you    388   1.1  0.9 41011204 151220   ??  S     7:39AM   0:44.10 Finder
! Busiest processor users first.

@ ps aux -m
USER   PID  %CPU %MEM      VSZ    RSS   TT  STAT STARTED      TIME COMMAND
you    312  12.4  3.1 41822304 521004   ??  S     8:02AM   4:11.20 Safari
you   4213   6.8  1.2 41200112 201448 s000  R+    8:31AM   1:02.44 node server.js
you    388   1.1  0.9 41011204 151220   ??  S     7:39AM   0:44.10 Finder
! Biggest memory users first.

@ ps -axo pid,etime,command
  PID  ELAPSED COMMAND
  312 01:12:02 /Applications/Safari.app/Contents/MacOS/Safari
 4213    43:02 node server.js
 4388    12:44 python3 -m http.server 8000

@ ps -o pid,ppid,command -p
  PID  PPID COMMAND
 4213  5120 node server.js

@ qlmanage -p
! Opens a Quick Look window showing the file.

@ qlmanage -t -s -o
* photo.jpg produced one thumbnail
! A thumbnail, sized by the number after -s, is saved in the folder after -o.

@ qlmanage -m
server: com.apple.quicklook
  plugins:
    public.image -> /System/Library/QuickLook/Image.qlgenerator
    public.text -> /System/Library/QuickLook/Text.qlgenerator

@ read -s
Password:
! What you type is not shown.

@ read -q
Continue? [y/n] y
! Waits for one key and succeeds only if it is y, so a command joined on with && runs only then.

@ read -t
! Waits for a line for up to the number of seconds after -t, then gives up.

@ while -r
Buy milk
Call ana
Ship it
! The commands between do and done run once for each line read, and they decide what prints. Shown here: a loop that echoes each line.

@ readlink -n
/Users/you/projects/atlas/notes.txt
! Prints where the link points, with no newline after it.

@ renice -p
! Sets that process's priority to the number you gave (with -n, adds that number to it). Higher numbers mean lower priority; raising priority needs sudo. Prints nothing.

@ renice -u
! Sets the priority of every process that user owns to the number you gave (with -n, adds that number to it). Higher numbers mean lower priority; raising priority needs sudo. Prints nothing.

@ renice -5 -p
! Gives that process priority -5, higher than usual (with -n, moves it five steps up). Needs sudo. Prints nothing.

@ route -n get -inet6
   route to: 2606:2800:21f:cb07:6820:80da:af6b:8b2c
    gateway: fe80::1%en0
  interface: en0

@ route add -n -net
add net 10.0.0.0: gateway 192.168.1.1

@ route add -n -host
add host 93.184.215.14: gateway 192.168.1.1

@ route add -n -net -interface
add net 10.0.0.0: gateway en0

@ route -n change -net
change net 10.0.0.0: gateway 192.168.1.1

@ route delete -n -net
delete net 10.0.0.0

@ route flush -n
default              192.168.1.1          done
10.0.0.0             192.168.1.1          done

@ route monitor -n
got message of size 164 on Thu Dec 10 09:14:02 2026
RTM_ADD: Add Route: len 164, pid: 214, seq 12, errno 0
! Keeps printing changes until you press Control-C.

@ rsync -av
sending incremental file list
./
notes.txt
photos/cat.jpg

sent 49,402 bytes  received 57 bytes  98,918.00 bytes/sec

@ rsync -avz
sending incremental file list
folder/notes.txt
folder/report.pdf

sent 21,118 bytes  received 57 bytes  42,350.00 bytes/sec
! Compressed on the way, so less is sent.

@ rsync -av --delete
sending incremental file list
deleting old-draft.txt
notes.txt

sent 214 bytes  received 41 bytes  510.00 bytes/sec

@ rsync -avn
sending incremental file list
./
notes.txt
photos/cat.jpg

sent 124 bytes  received 19 bytes  (DRY RUN)
! Only lists what would be copied. Nothing is changed.

@ rsync -avP
sending incremental file list
movie.mov
    524,288,000  62%  48.21MB/s    0:00:06
! Shows progress, and keeps part-copied files so it can resume.

@ rsync -av --exclude={{pattern}}
sending incremental file list
./
notes.txt
report.pdf
! Files matching the pattern are skipped.

@ rsync -av -e
sending incremental file list
notes.txt

sent 214 bytes  received 41 bytes  170.00 bytes/sec
! Connects using the command after -e, such as ssh with your own port or key.

@ sample -file
Sampling process 4213 for 10 seconds with 1 millisecond of run time between samples
Sample analysis of process 4213 written to file report.txt
! Samples for the number of seconds you give (10 if none) and saves the report in the file named after -file. 10 seconds and report.txt are shown here.

@ sample -wait
Waiting for process MyApp to appear...
! Once the program starts, samples it for the number of seconds you give (10 if none).

@ say -v
! Speaks the text in the voice you named.

@ say -r
! Speaks at the speed you give, in words a minute.

@ say -f
! Reads the whole file aloud.

@ say --file-format=m4af -o
! Saves the speech as an M4A audio file instead of playing it.

@ say -a ?
   59 MacBook Pro Speakers
   71 USB Headphones

@ say -i
! Speaks the text, highlighting each word as it is said.

@ scp -r
notes.txt                                     100%   71     4.1KB/s   00:00
report.pdf                                    100%   48KB   1.2MB/s   00:00

@ scp -P
notes.txt                                     100%   71     4.1KB/s   00:00
! Connects on the port you gave.

@ scp -i
notes.txt                                     100%   71     4.1KB/s   00:00
! Signs in with that key file.

@ scp -C
server.log                                    100%  514    31.0KB/s   00:00
! Compressed on the way.

@ screencapture -x
! Saves a picture of the whole screen, without the shutter sound.

@ screencapture -i
! Lets you drag out an area, then saves just that.

@ screencapture -iw
! Lets you click one window, then saves a picture of it.

@ screencapture -iwo
! Saves the window you click, without its shadow.

@ screencapture -ic
! Lets you drag out an area and puts it on the clipboard. No file is made.

@ screencapture -T
! Waits the number of seconds after -T, then takes the picture.

@ screencapture -R
! Saves only the area given after -R: distance from the left, distance from the top, width and height.

@ screencapture -t
! Saves the picture in the format named after -t, such as jpg, png or pdf.

@ screencapture -C
! Includes the pointer in the picture.

@ screencapture -m
! Captures only the main screen.

@ scutil -r -W
Reachable
! Keeps watching and prints again whenever this changes.

@ scutil --renew
! Asks the network for a fresh address on that interface. Prints nothing.

@ scutil -w -t
! Waits until the system setting (dynamic store key) you named exists, for at most the seconds you give after -t (0 means no limit). Prints nothing.

@ security add-generic-password -s -a -w
! Saves the password in your keychain under that service and account.

@ security find-generic-password -s -w
correct-horse-battery-staple

@ security delete-generic-password -s
keychain: "/Users/you/Library/Keychains/login.keychain-db"
class: "genp"
password has been deleted.

@ security find-generic-password -D -a -w
wifi-password-1234

@ security find-identity -v -p
  1) 3A9F11C27B405EAA10926D331F84C07E5D2B9A41 "Developer ID Application: You (AB12CD34EF)"
     1 valid identities found

@ set -euo
! The script now stops at the first error, unset variable or failed pipe. Prints nothing.

@ sftp -P
Connected to example.com.
sftp>
! Connects on the port you gave.

@ sftp -i
Connected to example.com.
sftp>
! Signs in with that key file.

@ sftp -b
sftp> cd uploads
sftp> put report.pdf
Uploading report.pdf to /home/you/uploads/report.pdf

@ shasum -a
(the file's hash)  notes.txt
! The number after -a picks the method, and with it the length of the hash: 40 characters for 1, 64 for 256, 128 for 512.

@ shortcuts run -i
! Runs the shortcut, giving it the file as input.

@ shortcuts run -i -o
! Runs the shortcut on the file and saves what it produces.

@ sips -Z --out
/Users/you/pictures/1.jpg
  /Users/you/pictures/small.jpg
! The longer side becomes the number of pixels you gave; the original is untouched.

@ sips -Z
/Users/you/pictures/1.jpg
! The longer side becomes the number of pixels you gave. This changes the original unless you name another file with -o.

@ sips -z --out
/Users/you/pictures/1.jpg
  /Users/you/pictures/resized.jpg
! Resized to exactly the height and width you gave (height comes first), even if that stretches the picture.

@ sips -s --out
/Users/you/pictures/1.jpg
  /Users/you/pictures/copy.jpg
! Saves a copy with the property you named (such as the format or quality) set; the original is untouched.

@ sips -r --out
/Users/you/pictures/1.jpg
  /Users/you/pictures/turned.jpg
! Turned clockwise by the number of degrees you gave.

@ sips -f --out
/Users/you/pictures/1.jpg
  /Users/you/pictures/mirrored.jpg

@ sips -c --out
/Users/you/pictures/1.jpg
  /Users/you/pictures/cropped.jpg
! Cut down to the height and width you gave (height first), from the middle unless you add --cropOffset.

@ sips -s
/Users/you/pictures/1.jpg
! Sets the property you named to the value you gave. This changes the original unless you name another file with -o.

@ softwareupdate -d -a
Software Update Tool
Downloading macOS Update
Downloaded macOS Update
! Downloads every update without installing.

@ softwareupdate -i -a --os-only
Software Update Tool
Installing macOS Update
Done. Restart to finish.

@ softwareupdate -i -a --safari-only
Software Update Tool
Installing Safari
Done with Safari

@ softwareupdate --install-rosetta --agree-to-license
Install of Rosetta 2 finished successfully

@ set -a
! From now on, every variable that gets set, including by a file you source, is passed on to the programs you start. Prints nothing.

@ spctl -a -v
/Applications/MyApp.app: accepted
source=Notarized Developer ID

@ spctl -a -v -t install
installer.pkg: accepted
source=Developer ID Installer

@ spctl -a -vv
MyApp.app: accepted
source=Notarized Developer ID
origin=Developer ID Application: You (AB12CD34EF)

@ split -l
! Writes the file out in pieces with as many lines each as you give, named xaa, xab, xac … (a prefix typed after the file name replaces the x).

@ split -b
! Writes the file out in pieces of the size you give, named xaa, xab, xac … (a prefix typed after the file name replaces the x).

@ split -n
! Cuts the file into as many pieces as you give, named xaa, xab … (a prefix typed after the file name replaces the x). All are the same size except the last, which takes what is left.

@ split -d -l
! Writes numbered pieces x00, x01, x02 … (a prefix typed after the file name replaces the x), with as many lines each as you give.

@ ssh -p
Last login: Wed Dec  9 18:02:11 2026 from 192.168.1.20
you@server:~$
! Connects on the port you gave.

@ ssh -i
Last login: Wed Dec  9 18:02:11 2026 from 192.168.1.20
you@server:~$
! Signs in with that key file.

@ ssh -J
Last login: Wed Dec  9 18:02:11 2026 from jump.example.com
you@server:~$
! Goes through the jump host to reach the server.

@ ssh -L -fN
! Stays in the background. The local port you gave now leads, by way of the server, to the host and port you named.

@ ssh -A
you@server:~$ ssh-add -l
256 SHA256:Tq1n you@Atlas-Mac (ED25519)
! The server can use your local keys while you are connected.

@ ssh -v
debug1: Connecting to example.com [93.184.215.14] port 22.
debug1: Connection established.
debug1: Offering public key: /Users/you/.ssh/id_ed25519
debug1: Authentication succeeded (publickey).
you@server:~$

@ ssh-add --apple-use-keychain
Identity added: /Users/you/.ssh/id_ed25519 (you@Atlas-Mac)
! The passphrase is remembered in your keychain.

@ ssh-add -t
Identity added: /Users/you/.ssh/id_ed25519 (you@Atlas-Mac)
! The agent forgets the key once the time you gave has passed.

@ ssh-keygen -t -C
Generating public/private <type> key pair.
Enter file in which to save the key (/Users/you/.ssh/id_<type>):
Your public key has been saved in /Users/you/.ssh/id_<type>.pub
! <type> is the kind of key you named after -t, such as ed25519 or rsa.

@ ssh-keygen -t rsa -b -C
Generating public/private rsa key pair.
Enter file in which to save the key (/Users/you/.ssh/id_rsa):
Your public key has been saved in /Users/you/.ssh/id_rsa.pub

@ ssh-keygen -lf
256 SHA256:Tq1nQ8c3m0Xv5pYb2Lw9sKd4Rf7Hj1Za6Ne0Ug3Io8c you@Atlas-Mac (ED25519)

@ ssh-keygen -y -f
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ3kQm8v0pXbL9sKd4Rf7Hj1Za6Ne0Ug3Io8cTq1nQ you@Atlas-Mac

@ ssh-keygen -p -f
Enter old passphrase:
Enter new passphrase (empty for no passphrase):
Your identification has been saved with the new passphrase.

@ strings -n
/usr/lib/libSystem.B.dylib
Usage: atlas [options]
connection refused

@ strings -t
    1750 /usr/lib/libSystem.B.dylib
   15040 Usage: atlas [options]
   15070 connection refused
! Each line starts with its position in the file, written in the base you chose: d for decimal, o for octal, x for hexadecimal.

@ su -c
Password:
! On a Mac, -c goes after the user name (su ana -c 'command'): that user's shell runs the one command and returns. Before the name, su does not accept it.

@ sudo -e
! Opens a copy of the file you named in your editor; saving writes it back with administrator rights.

@ tee -a
(the lines piped into it)
! Adds what is piped in to the end of the file, and prints it too.

@ swift build -c release
Building for production...
Build complete! (21.4s)

@ swift test --filter
Test Suite 'TestName' started.
Test Suite 'TestName' passed.
	 Executed 3 tests, with 0 failures in 0.012 seconds

@ swift package init --type
Creating <type> package: atlas
Creating Package.swift
Creating Sources/
! Sets up a new package in this folder, of the type you named after --type.

@ sysadminctl -addUser -fullName -password
User password:
sysadminctl: Creating user record…

@ sysadminctl -resetPasswordFor -newPassword
New password:
sysadminctl: Resetting password…

@ sysadminctl -deleteUser
sysadminctl: Killing all processes for UID 503
sysadminctl: Deleting user record
! Deletes the account. The user's home folder is removed too, unless you add -keepHome.

@ sysctl -a
hw.ncpu: 10
machdep.cpu.brand_string: Apple M1 Pro
machdep.cpu.core_count: 10

@ test -f
! Checks whether the file exists. Prints nothing: a command after && runs only if it does, one after || only if it does not.

@ test -d
! Checks whether the folder exists. Prints nothing: a command after && runs only if it does, one after || only if it does not.

@ [[ -s
! Checks that the file exists and is not empty. Prints nothing: a command after && runs only if so, one after || only if not.

@ [[ -n
! Checks that the text is not empty. Prints nothing: a command after && runs only if so, one after || only if not.

@ textutil -convert
! Writes a copy in the format you chose, beside the original with the matching extension (or under the name given with -output). Prints nothing.

@ textutil -cat -output
! Joins the documents, in the order given, into the one file named after -output.

@ tmutil startbackup --block
Backing up to /Volumes/Backup
Backup completed.
! Waits until the backup is finished.

@ tmutil addexclusion -p
! Time Machine will skip whatever is at that path. If you move the item somewhere else, it is backed up again.

@ tmux new -s
(the new session fills the screen, unless -d is given)
! Starts a new session with that name and switches to it. With -d it stays in the background instead; with -A it rejoins that session if it already exists.

@ tmux attach -t
! Reconnects to the session, with everything still running.
[work] 0:zsh*  1:node-                               "Atlas-Mac" 09:14

@ tmux new -As
! Attaches to the session if it exists, and starts it if not.
[work] 0:zsh*                                        "Atlas-Mac" 09:14

@ tmux kill-session -t
! Closes that session and everything running in it. With -a it is the REVERSE: every other session is closed and the named one is kept. With -C nothing is closed; only its alerts are cleared.

@ tmux split-window -h
! Splits the pane into two, side by side.

@ tmux split-window -v
! Splits the pane into two, one above the other.

@ top -o
PID    COMMAND      %CPU TIME     MEM
312    Safari       12.4 04:11.20 521M
4213   node         6.8  01:02.44 201M
388    Finder       1.1  00:44.10 151M
! Sorted by whatever you named after -o, highest first (these example rows are in memory order). Press q to quit.

@ top -o -n
PID    COMMAND      %CPU TIME     MEM
312    Safari       12.4 04:11.20 521M
4213   node         6.8  01:02.44 201M
! Lists no more processes than the number you gave, from the top of your sort order.

@ top -pid
PID    COMMAND      %CPU TIME     MEM
4213   node         6.8  01:02.44 201M
! Watches that one process.

@ top -l -n -stats
Processes: 412 total, 3 running
PID    COMMAND      %CPU MEM
312    Safari       12.4 521M
4213   node         6.8  201M
! Prints as many snapshots as -l says (0 means keep going), with the columns you named after -stats.

@ traceroute -n
 1  192.168.1.1  2.104 ms  1.882 ms  1.901 ms
 2  10.20.0.1  9.551 ms  9.012 ms  9.220 ms
 3  93.184.215.14  18.441 ms  18.102 ms  18.337 ms

@ traceroute -I
 1  router.lan (192.168.1.1)  2.104 ms  1.882 ms  1.901 ms
 2  example.com (93.184.215.14)  18.441 ms  18.102 ms  18.337 ms
! Uses ping packets, which more routers answer.

@ traceroute -P -p
 1  router.lan (192.168.1.1)  2.104 ms  1.882 ms  1.901 ms
 2  example.com (93.184.215.14)  18.441 ms  18.102 ms  18.337 ms
! Probes with the protocol you chose, starting at the port you gave and counting up (add -e to keep the port fixed).

@ traceroute -m
 1  router.lan (192.168.1.1)  2.104 ms  1.882 ms  1.901 ms
 2  10.20.0.1  9.551 ms  9.012 ms  9.220 ms
! Gives up after the number of hops you gave.

@ traceroute -q
 1  router.lan (192.168.1.1)  2.104 ms
 2  10.20.0.1  9.551 ms
 3  example.com (93.184.215.14)  18.441 ms
! Each hop gets as many probes, and so times, as the number you give (one in this example).

@ traceroute -w
 1  router.lan (192.168.1.1)  2.104 ms  1.882 ms  1.901 ms
 2  * * *
! Waits for each reply no longer than the seconds you gave. A * means none came.

@ traceroute -f
 3  172.16.4.1  12.004 ms  11.870 ms  12.114 ms
 4  example.com (93.184.215.14)  18.441 ms  18.102 ms  18.337 ms
! Skips the nearer hops and starts at the hop number you gave (3 in this example).

@ traceroute -a
 1  [AS0] router.lan (192.168.1.1)  2.104 ms  1.882 ms  1.901 ms
 2  [AS64500] 10.20.0.1 (10.20.0.1)  9.551 ms  9.012 ms  9.220 ms
 3  [AS15133] example.com (93.184.215.14)  18.441 ms  18.102 ms  18.337 ms

@ traceroute -i
 1  router.lan (192.168.1.1)  2.104 ms  1.882 ms  1.901 ms
! Sent through the interface you named.

@ traceroute -S
 1  router.lan (192.168.1.1)  2.104 ms  1.882 ms  1.901 ms (0% loss)
 2  10.20.0.1  9.551 ms  9.012 ms * (33% loss)

@ tshark -i
Capturing on 'en0'
    1   0.000000 192.168.1.20 → 93.184.215.14 TCP 78 52114 → 443 [SYN]
    2   0.018668 93.184.215.14 → 192.168.1.20 TCP 74 443 → 52114 [SYN, ACK]

@ tshark -i -c
Capturing on 'en0'
    1   0.000000 192.168.1.20 → 93.184.215.14 TCP 78 52114 → 443 [SYN]
    2   0.018668 93.184.215.14 → 192.168.1.20 TCP 74 443 → 52114 [SYN, ACK]
! Stops by itself after as many packets as you gave.

@ tshark -i -f
Capturing on 'en0'
    1   0.000000 192.168.1.20 → 93.184.215.14 HTTP 101 GET / HTTP/1.1
    2   0.031573 93.184.215.14 → 192.168.1.20 HTTP 83 HTTP/1.1 200 OK
! Only packets that match your capture filter are captured.

@ tshark -i -w
Capturing on 'en0'
214 packets captured
! Saved to the file instead of printed.

@ tshark -i -a -w
Capturing on 'en0'
86 packets captured
! Stops by itself when it reaches the limit you gave (such as a time, file size or packet count).

@ tshark -r
    1   0.000000 192.168.1.20 → 93.184.215.14 TCP 78 52114 → 443 [SYN]
    2   0.018668 93.184.215.14 → 192.168.1.20 TCP 74 443 → 52114 [SYN, ACK]
    3   0.886000 192.168.1.20 → 192.168.1.1  DNS 71 Standard query A example.com

@ tshark -r -Y
    3   0.886000 192.168.1.20 → 192.168.1.1  DNS 71 Standard query A example.com
    4   0.901427 192.168.1.1  → 192.168.1.20 DNS 87 Standard query response A 93.184.215.14
! Prints only the packets that match your filter (this example shows what a DNS filter would keep).

@ tshark -r -V
Frame 1: 78 bytes on wire, 78 bytes captured
Ethernet II, Src: a4:83:e7:2b:10:4c, Dst: 3c:37:86:1a:9f:01
Internet Protocol Version 4, Src: 192.168.1.20, Dst: 93.184.215.14
Transmission Control Protocol, Src Port: 52114, Dst Port: 443

@ tshark -r -x
0000  3c 37 86 1a 9f 01 a4 83 e7 2b 10 4c 08 00 45 00   <7.......+.L..E.
0010  00 40 1c 46 40 00 40 06 b1 e6 c0 a8 01 14 5d b8   .@.F@.@.......].

@ tshark -r -T fields -e
192.168.1.20	93.184.215.14
93.184.215.14	192.168.1.20
192.168.1.20	192.168.1.1

@ tshark -r -T json
[
  {"_source": {"layers": {"ip": {"ip.src": "192.168.1.20", "ip.dst": "93.184.215.14"}}}}
]

@ tshark -r --export-objects
! Saves the files sent over the protocol you named (such as HTTP or SMB) in the capture into the folder.

@ tshark -r -q -z
(the summary table that -z asks for)
! Prints only the statistic named after -z (conv,tcp, for example, lists TCP conversations), not the packets.

@ type -f
git is /usr/bin/git
! If the name is a shell function, prints its whole body too.

@ umount -f
! Disconnects the volume even if files on it are still open.

@ unalias -a
! Removes every alias in this shell. Prints nothing.

@ unalias -m
! Removes every alias whose name matches the pattern. Prints nothing.

@ unset -f
! Removes the function. Prints nothing.

@ unset -m
! Removes every variable whose name matches the pattern. Prints nothing.

@ vim -R
Buy milk
Call ana
Ship it
~
"notes.txt" [readonly] 3L, 26B

@ vim -d
apple          │apple
banana         │blueberry
cherry         │cherry
               │date
! Shows the two files side by side with differences marked. Type :qa to quit.

@ vim -u
! Opens the file using the settings file named after -u instead of your usual setup. The name NONE loads no settings or plugins at all.

@ vim -r
(the recovered file, or a list of swap files)
! With a file name, recovers unsaved changes from the swap file left by a crash. On its own, it only lists the swap files it finds.

@ vm_stat -c
Mach Virtual Memory Statistics: (page size of 16384 bytes)
    free   active   specul inactive throttle    wired
   41822   402113     8114   388102        0   118204

@ w -i
 9:14  up 1 day,  1:35, 3 users, load averages: 1.84 1.71 1.66
USER       TTY      FROM    LOGIN@  IDLE WHAT
you        s000     -       7:39      2 -zsh
ana        s002     192.168.1.34 8:20  41  vim report.txt
you        console  -       7:39   1:35 -
! Sorted by how long each has been idle.

@ w -h
you        console  -       7:39   1:35 -
you        s000     -       7:39      2 -zsh
ana        s002     192.168.1.34 8:20  41  vim report.txt

@ whence -m
/usr/bin/git
/opt/homebrew/bin/git-lfs
/opt/homebrew/bin/gitk

@ which -s
/opt/homebrew/bin/git -> /opt/homebrew/Cellar/git/2.52.0/bin/git
! In zsh, prints where the command is and, if that is a link, the real file it points to.

@ who -H -u
NAME             LINE         TIME         IDLE       PID FROM
you              console      Dec 10 07:39 01:35      102
you              ttys000      Dec 10 07:39   .       5120
ana              ttys002      Dec 10 08:20 00:41     5988 (192.168.1.34)

@ wireshark -r -Y
! Opens the capture showing only packets that match the filter.

@ wireshark -r -J
! Opens the capture and jumps to the first packet that matches.

@ wireshark -n
! Opens the capture showing numbers instead of host and port names.

@ wireshark -k -i
! Opens Wireshark and starts capturing on that interface at once.

@ wireshark -k -i -f
! Starts capturing at once, keeping only packets that match your capture filter.

@ wireshark -k -i -w
! Starts capturing at once and saves to that file.

@ wireshark -C
! Opens Wireshark with that profile's columns and colours.

@ xattr -dr
! Removes the attribute you named from the folder and everything in it (com.apple.quarantine is the downloaded-from-the-internet mark). Prints nothing.

@ xattr -r
folder/notes.txt: com.apple.metadata:kMDItemWhereFroms
folder/App.app: com.apple.quarantine

@ xattr -lx
com.apple.quarantine:
00000000  30 30 38 31 3B 36 37 35 38 3B 53 61 66 61 72 69  |0081;6758;Safari|

@ xcode-select -s
! Command line tools now come from that copy of Xcode. Prints nothing.

@ xcode-select --reset
! Goes back to the default tools. Prints nothing.

@ xcodebuild -scheme
=== BUILD TARGET MyApp ===
CompileSwift normal arm64
** BUILD SUCCEEDED **
! This shows a build, which is the default. If the line says clean, test or archive, it does that instead and ends with CLEAN, TEST or ARCHIVE SUCCEEDED.

@ xcodebuild -scheme -destination test
Test Suite 'All tests' started
Test Case 'testLogin' passed (0.012 seconds)
** TEST SUCCEEDED **

@ xcrun --show-sdk-path --sdk
/Applications/Xcode.app/Contents/Developer/Platforms/<Platform>.platform/Developer/SDKs/<Platform>.sdk
! <Platform> follows the SDK you named: MacOSX for macosx, iPhoneOS for iphoneos, iPhoneSimulator for iphonesimulator.

@ xxd -l
00000000: 4275 7920 6d69 6c6b 0a43 616c 6c20 616e  Buy milk.Call an
! Stops after as many bytes as you give (16 in this example).

@ xxd -b -l
00000000: 01000010 01110101 01111001 00100000 01101101 01101001  Buy mi
00000006: 01101100 01101011                                      lk
! Writes the bytes as ones and zeros, stopping after as many as you give (8 in this example).

@ xz -k
! Keeps the original file: xz writes file.xz beside it, or with -d unpacks file.xz and keeps the .xz.

@ xz -T
! Compresses using as many threads as you give (0 means one for every processor core).

@ xz -d
! Unpacks file.xz back to the original and removes the .xz.

@ cpio
2 blocks
! Copies files into or out of an archive: -o packs the files named to it, -i unpacks an archive onto the disk, -p copies files into another folder.

@ git
usage: git [-v | --version] [-h | --help] <command> [<args>]
! This is what git prints on its own. If you typed a command after it, there is no example for that one yet, and it may do something quite different.

@ brew
Example usage:
  brew search TEXT|/REGEX/
  brew install FORMULA|CASK...
! This is what brew prints on its own. If you typed a command after it, there is no example for that one yet, and it may change what is installed.

@ spctl
(no example output for this form)
! Some forms of spctl only check an app; others, such as --global-disable (or the older --master-disable) and --add, are meant to change what this Mac allows to run.

@ hdiutil
Usage: hdiutil <verb> <options>
! This is what hdiutil prints on its own. If you typed a verb after it, there is no example for that one yet, and it may change disks or images.

@ pkgutil
(no example output for this form)
! Some forms of pkgutil only report. Others change things: --forget erases the record that a package was installed, and --flatten writes a new .pkg file.

@ xcrun
(whatever that tool prints)
! Finds the named tool inside Xcode and runs it with the rest of the line (with -f it only prints where the tool is). There is no example of that tool's output.

@ log diagnose
(diagnostic details about the log archive)
! Prints diagnostic information about a log archive.

@ log repack
! Makes a new log archive holding only the entries that match; the original is not rewritten.

@ log emit
! Writes one message into the system log. Prints nothing.

@ dscl
(no example output for this form)
! Some forms of dscl only read. Others, such as -create, -change, -append and -delete, alter users and groups at once, and a delete cannot be undone.

@ softwareupdate
Software Update Tool
! There is no example for this form. Some forms of softwareupdate download or install updates.

@ npm
Usage: npm <command>
! This is what npm prints on its own. If you typed a command after it, there is no example for that one yet, and it may change packages or your account.

@ docker
Usage:  docker [OPTIONS] COMMAND
! This is what docker prints on its own. If you typed a command after it, there is no example for that one yet, and it may stop or change containers and images.

@ defaults
Command line interface to a user's defaults.
! This is the help text. If you typed a command after defaults, there is no example for that one yet, and it may change saved settings.

@ gzip -c
(the compressed bytes, or with -d the unpacked contents)
! Writes to the screen or into a pipe. The file on disk stays as it is.

@ gunzip -l
  compressed uncompressed  ratio uncompressed_name
         214          514  58.4% server.log

@ unzip -t
Archive:  archive.zip
    testing: notes.txt                OK
    testing: report.pdf               OK
No errors detected in compressed data of archive.zip.

@ unzip -p
! Prints the contents of the files, without writing anything to disk.
Buy milk
Call ana
Ship it

@ sudo -u
! Runs the command as that user instead of as you.

@ dscl -passwd
New Password:
! Changes that user's password.

@ pkgutil --expand
! Unpacks the package into the folder, so you can look inside without installing.

@ tmux rename-session -t
! Renames that session. Prints nothing.

@ env -u
! Runs the command without that variable in its environment.

@ bzip2 -d -c
! Prints what is inside the .bz2 and leaves the file as it is.
buy milk
call the bank

@ openssl enc -d -aes-256-cbc -salt -pbkdf2 -in -out
enter AES-256-CBC decryption password:
! Writes the readable file back.

@ netstat -an -p tcp
Active Internet connections (including servers)
Proto Recv-Q Send-Q  Local Address          Foreign Address        (state)
tcp4       0      0  192.168.1.20.52114     93.184.215.14.443      ESTABLISHED
tcp4       0      0  *.3000                 *.*                    LISTEN
tcp46      0      0  *.8000                 *.*                    LISTEN
tcp4       0      0  127.0.0.1.5432         *.*                    LISTEN

@ netstat -an -f inet
Active Internet connections (including servers)
Proto Recv-Q Send-Q  Local Address          Foreign Address        (state)
tcp4       0      0  192.168.1.20.52114     93.184.215.14.443      ESTABLISHED
tcp4       0      0  *.3000                 *.*                    LISTEN
udp4       0      0  *.5353                 *.*

@ mdls -name kMDItemPixelWidth -name kMDItemPixelHeight
kMDItemPixelHeight = 3024
kMDItemPixelWidth  = 4032

@ fold -w
! Breaks every line that is longer than the number of columns given after -w.

@ git clean -fd
! Deletes untracked files and folders. There is no undo.
Removing build/
Removing debug.log

@ mdutil -i on
! Turns Spotlight indexing on for that volume.
/:
	Indexing enabled.

@ env -C
! Runs the command from the folder given after -C.

@ env -P
! Looks for the command in the folders given after -P, instead of the ones in PATH.
"""#
}
