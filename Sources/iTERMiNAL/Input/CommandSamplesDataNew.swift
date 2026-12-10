import Foundation

/// Example output for the programs added after the first set. All of it is
/// made up: nothing here was captured from a real run.
extension CommandSamples {
    static let addedText = #"""
@ file
notes.txt:  ASCII text
photo.jpg:  JPEG image data, JFIF standard 1.01, 3024x4032
backup.zip: Zip archive data, at least v2.0 to extract
script.sh:  Bourne-Again shell script text executable, ASCII text

@ file -b
ASCII text

@ file --mime-type
notes.txt: text/plain

@ readlink
../Cellar/python@3.13/3.13.1/bin/python3

@ readlink -f
/opt/homebrew/Cellar/python@3.13/3.13.1/bin/python3.13

@ realpath
/Users/you/work/notes.txt

@ mktemp
/var/folders/9k/x1/T/tmp.Xa81kQz2Rm

@ mktemp -d
/var/folders/9k/x1/T/tmp.Pq7LmN0aWc

@ chflags
! Changes the file's flags. Nothing prints.

@ umask
022

@ umask -S
u=rwx,g=rx,o=rx

@ ditto
! Copies the files, keeping Mac metadata. Nothing prints.

@ mdls
kMDItemContentType      = "public.jpeg"
kMDItemDisplayName      = "photo.jpg"
kMDItemFSSize           = 2411820
kMDItemPixelHeight      = 4032
kMDItemPixelWidth       = 3024
kMDItemContentCreationDate = 2026-11-02 14:31:08 +0000

@ mdls -name kMDItemCFBundleIdentifier -raw
com.apple.Safari

@ cmp
notes.txt old-notes.txt differ: char 14, line 2

@ cmp -s
same

@ cmp -l
 14 142 164
 15  97 105

@ comm
apple
		banana
	cherry
		date

@ comm -12
banana
date

@ comm -23
apple

@ comm -13
cherry

@ shasum
9f2c4e1a7b8d3056c1e4f9a2b7d8e3c5a1f6b4d2e9c8a7f5b3d1e6c4a2f8b9d0  backup.dmg

@ shasum -a 256 -c
backup.dmg: OK

@ md5
MD5 (notes.txt) = 6f5902ac237024bdd0c176cb93063dc4

@ md5 -q
6f5902ac237024bdd0c176cb93063dc4

@ md5 -r
1a79a4d60de6718e8e5b326e338ae533 city.jpg
6f5902ac237024bdd0c176cb93063dc4 notes.txt

@ split
! Writes the pieces as part_aa, part_ab, part_ac. Nothing prints.

@ od
0000000    b   u   y       m   i   l   k  \n   c   a   l   l      \t   t
0000020    h   e       b   a   n   k  \n
0000027

@ xxd
00000000: 6275 7920 6d69 6c6b 0a63 616c 6c20 7468  buy milk.call th
00000010: 6520 6261 6e6b 0a                        e bank.

@ xxd -p
627579206d696c6b0a

@ xxd -r -p
hello

@ hexdump
00000000  62 75 79 20 6d 69 6c 6b  0a 63 61 6c 6c 20 74 68  |buy milk.call th|
00000010  65 20 62 61 6e 6b 0a                              |e bank.|
00000017

@ strings
/usr/lib/dyld
libSystem.B.dylib
usage: %s [-v] file
version 2.4.1
https://example.com/update

@ paste
ana	admin
ben	staff
cleo	staff

@ paste -s -d ,
ana,ben,cleo

@ join
ana admin /bin/zsh
ben staff /bin/bash

@ join -v 1
cleo staff

@ fold
The quick brown fox jumps over the lazy dog and then keeps
running until it reaches the end of the very long line.

@ iconv
Cafe creme brulee

@ iconv -l
ANSI_X3.4-1968 ASCII US-ASCII
UTF-8
UTF-16
ISO-8859-1 LATIN1
WINDOWS-1252 CP1252

@ textutil
! Writes the converted file next to the original. Nothing prints.

@ textutil -convert txt -stdout
Meeting notes
1. Budget approved.
2. Launch moved to March.

@ textutil -info
File: report.rtf
  Type: rich text format (RTF)
  Size: 4821 bytes
  Length: 312 characters

@ printf
hello

@ printf '%05d\n'
00042

@ printf '%.2f\n'
3.14

@ bc
84

@ bc -l
12.00000000000000000000

@ diff -u
! Writes the differences to the patch file. Nothing prints.

@ patch
patching file notes.txt

@ patch --dry-run
checking file notes.txt

@ vim
! Opens the editor full screen. Type :wq to save and quit, :q! to quit without saving.

@ nano
! Opens the editor full screen. Control-O saves, Control-X quits.

@ gzip -l
  compressed uncompressed  ratio uncompressed_name
        1824         6144  70.3% notes.txt

@ gzip -t
! Checks the file. Nothing prints when it is fine.

@ gunzip -c
buy milk
call the bank

@ bzip2
! Replaces the file with file.bz2. Nothing prints.

@ bzip2 -dc
buy milk
call the bank

@ xz
! Replaces the file with file.xz. Install xz with Homebrew first.

@ xz -l
Strms  Blocks   Compressed Uncompressed  Ratio  Check   Filename
    1       1      1,632 B      6,144 B  0.266  CRC64   notes.txt.xz

@ zcat
buy milk
call the bank

@ gzcat
buy milk
call the bank

@ cpio -o
12 blocks

@ cpio -it
./notes.txt
./todo.txt
./script.sh
12 blocks

@ cpio -idv
./notes.txt
./todo.txt
12 blocks

@ cpio -pd
8 blocks

@ top
Processes: 421 total, 2 running, 419 sleeping, 2104 threads
Load Avg: 1.84, 2.01, 1.97  CPU usage: 6.1% user, 3.4% sys, 90.5% idle
PhysMem: 11G used (2G wired), 4912M unused.

PID    COMMAND      %CPU  MEM
4213   node         12.4  184M
312    Safari       6.8   612M
388    Finder       0.4   96M

@ top -l 1 -n 0
Processes: 421 total, 2 running, 419 sleeping, 2104 threads
Load Avg: 1.84, 2.01, 1.97  CPU usage: 6.1% user, 3.4% sys, 90.5% idle
PhysMem: 11G used (2G wired), 4912M unused.

@ nice
! Runs the command at lower priority. Its output appears as usual.

@ renice
! Changes the priority. Nothing prints.

@ nohup
appending output to nohup.out

@ time
! Runs the command, then reports how long it took.
make build  0.42s user 0.08s system 91% cpu 0.548 total

@ sleep
! Waits, then carries on. Nothing prints.

@ vm_stat
Mach Virtual Memory Statistics: (page size of 16384 bytes)
Pages free:                              142011.
Pages active:                            388214.
Pages inactive:                          371902.
Pages wired down:                        131048.
Swapins:                                      0.
Swapouts:                                     0.

@ sample
Sampling process 4213 for 5 seconds with 1 millisecond of run time between samples
Analysis of sampling node (pid 4213) every 1 millisecond
Call graph:
    4210 Thread_8812   DispatchQueue_1: com.apple.main-thread
      4210 start  (in dyld)
        4210 main  (in node)

@ fs_usage
09:14:02.118  open        F=7   /Users/you/Library/Safari/History.db      0.000021  Safari.8812
09:14:02.119  stat64            /Users/you/Downloads                      0.000008  Safari.8812
09:14:02.140  close       F=7                                             0.000003  Safari.8812

@ uname
Darwin

@ uname -a
Darwin Atlas.local 25.6.0 Darwin Kernel Version 25.6.0 x86_64

@ uname -m
x86_64

@ uname -r
25.6.0

@ sw_vers
ProductName:		macOS
ProductVersion:		26.7
BuildVersion:		25G102

@ sw_vers --productVersion
26.7

@ sw_vers --buildVersion
25G102

@ sysctl -n machdep.cpu.brand_string
Intel(R) Core(TM) i7-9750H CPU @ 2.60GHz

@ sysctl -n hw.ncpu
12

@ sysctl -n hw.memsize
17179869184

@ sysctl -n hw.model
MacBookPro16,1

@ sysctl -n kern.boottime
{ sec = 1796198400, usec = 0 } Wed Dec  2 08:00:00 2026

@ sysctl
hw.ncpu: 12
hw.memsize: 17179869184
kern.ostype: Darwin

@ system_profiler
Hardware:
    Hardware Overview:
      Model Name: MacBook Pro
      Processor Name: 6-Core Intel Core i7
      Memory: 16 GB
      Serial Number (system): C02XXXXXXXXX

@ system_profiler SPPowerDataType
Power:
    Battery Information:
      Health Information:
          Cycle Count: 212
          Condition: Normal
          Maximum Capacity: 89%

@ system_profiler -listDataTypes
Available Datatypes:
SPHardwareDataType
SPSoftwareDataType
SPDisplaysDataType
SPUSBDataType
SPPowerDataType

@ hostname
Atlas.local

@ hostname -s
Atlas

@ uptime
 9:14  up 8 days, 2:11, 2 users, load averages: 1.84 2.01 1.97

@ w
 9:14  up 8 days,  2:11, 2 users, load averages: 1.84 2.01 1.97
USER     TTY      FROM    LOGIN@  IDLE WHAT
you      console  -       Wed08  8days -
ana      s001     10.0.0.7 08:50      2 vim report.txt

@ who
you      console      Dec  2 08:01
ana      ttys001      Dec 10 08:50 (10.0.0.7)

@ who -b
reboot   ~            Dec  2 08:00

@ who -q
you ana
# users = 2

@ whoami
you

@ id
uid=501(you) gid=20(staff) groups=20(staff),80(admin),12(everyone)

@ id -u
501

@ id -Gn
staff admin everyone

@ id -F
Your Name

@ groups
staff admin everyone

@ last
you       console                   Wed Dec  2 08:01   still logged in
ana       ttys001  10.0.0.7         Tue Dec  8 14:12 - 15:40  (01:28)
reboot    ~                         Wed Dec  2 08:00

@ last reboot
reboot    ~                         Wed Dec  2 08:00
reboot    ~                         Mon Nov 16 09:12

@ arch
i386

@ arch -x86_64
! Runs the command using the Intel version of the program.

@ ioreg
+-o AppleSmartBattery  <class AppleSmartBattery>
    {
      "CurrentCapacity" = 76
      "CycleCount" = 212
      "ExternalConnected" = Yes
    }

@ ioreg -p IOUSB
+-o Root Hub Simulation
  +-o USB Keyboard@14100000
  +-o USB Receiver@14200000

@ iostat
              disk0       cpu    load average
    KB/t  tps  MB/s  us sy id   1m   5m   15m
   24.18   31  0.73   6  3 91  1.84 2.01 1.97

@ sudo
! Asks for your password, then runs the command as administrator.

@ sudo -l
User you may run the following commands on Atlas:
    (ALL) ALL

@ su
Password:

@ passwd
Changing password for you.
Old Password:
New Password:
Retype New Password:

@ chsh
Changing shell for you.
Password for you:

@ dscl . list /Users
_www
daemon
nobody
root
you
ana

@ dscl . list /Users UniqueID
you 501
ana 502

@ dscl . read /Users
NFSHomeDirectory: /Users/ana
UniqueID: 502
UserShell: /bin/zsh

@ dscl . read /Groups/admin
GroupMembership: root you

@ dseditgroup -o read
dsAttrTypeStandard:GroupMembership -
		root
		you
dsAttrTypeStandard:PrimaryGroupID -
		80

@ dseditgroup -o checkmember
yes ana is a member of admin

@ dseditgroup
! Changes the group. Nothing prints.

@ sysadminctl -guestAccount status
sysadminctl[812]: Guest account is disabled.

@ sysadminctl -secureTokenStatus
sysadminctl[813]: Secure token is ENABLED for user ana

@ sysadminctl -screenLock status
sysadminctl[814]: screenLock delay is immediate

@ sysadminctl
! Changes the account. Prints a short confirmation.

@ nvram -p
SystemAudioVolume	%80
StartupMute	%00
prev-lang:kbd	en:0

@ nvram
SystemAudioVolume	%80

@ dig
;; QUESTION SECTION:
;example.com.			IN	A

;; ANSWER SECTION:
example.com.		300	IN	A	93.184.215.14

;; Query time: 18 msec

@ dig +short
93.184.215.14

@ dig +short MX
10 mail.example.com.

@ dig +short TXT
"v=spf1 -all"

@ dig +short -x
one.one.one.one.

@ dig +trace
.                       518400  IN  NS  a.root-servers.net.
com.                    172800  IN  NS  a.gtld-servers.net.
example.com.            172800  IN  NS  a.iana-servers.net.
example.com.            300     IN  A   93.184.215.14

@ nslookup
Server:		192.168.1.1
Address:	192.168.1.1#53

Non-authoritative answer:
Name:	example.com
Address: 93.184.215.14

@ host
example.com has address 93.184.215.14
example.com mail is handled by 10 mail.example.com.

@ host -t NS
example.com name server a.iana-servers.net.

@ nc -vz
Connection to example.com port 443 [tcp/https] succeeded!

@ nc -l
hello

@ nc
! Sends the text across the connection.

@ sftp
Connected to example.com.
sftp>

@ whois
Domain Name: EXAMPLE.COM
Registrar: Example Registrar, Inc.
Creation Date: 1995-08-14T04:00:00Z
Registry Expiry Date: 2027-08-13T04:00:00Z
Name Server: A.IANA-SERVERS.NET

@ nettop
                       bytes_in    bytes_out
Safari.312              48 MiB       3 MiB
node.4213              210 KiB      95 KiB
mDNSResponder.188       64 KiB      40 KiB

@ networkQuality
==== SUMMARY ====
Uplink capacity: 38.412 Mbps
Downlink capacity: 412.880 Mbps
Responsiveness: Medium (612 RPM)
Idle Latency: 18.2 milliseconds

@ ssh-add
Identity added: /Users/you/.ssh/id_ed25519 (you@atlas)

@ ssh-add -l
256 SHA256:Qm3b1xk8Rz0pT7dVnYc2sLhA9fEwJu4Gq6BtXoPi5Ds you@atlas (ED25519)

@ ssh-add -D
All identities removed.

@ ssh-agent
SSH_AUTH_SOCK=/tmp/ssh-XXXXab12/agent.5120; export SSH_AUTH_SOCK;
SSH_AGENT_PID=5121; export SSH_AGENT_PID;
echo Agent pid 5121;

@ ssh-agent -k
unset SSH_AUTH_SOCK;
unset SSH_AGENT_PID;
echo Agent pid 5121 killed;

@ openssl rand -base64
q3Zt9xVb1nMk7Lp0RsAe5WdUy2HcJf8G

@ openssl rand -hex
9f2c4e1a7b8d3056c1e4f9a2b7d8e3c5a1f6b4d2e9c8a7f5b3d1e6c4a2f8b9d0

@ openssl dgst
SHA256(notes.txt)= 9f2c4e1a7b8d3056c1e4f9a2b7d8e3c5a1f6b4d2e9c8a7f5b3d1e6c4a2f8b9d0

@ openssl s_client
notBefore=Jan 15 00:00:00 2026 GMT
notAfter=Feb 15 23:59:59 2027 GMT

@ openssl x509
Certificate:
    Subject: CN=example.com
    Issuer: CN=Example CA
    Validity
        Not After : Feb 15 23:59:59 2027 GMT

@ openssl
! Writes the result to the output file.

@ security find-generic-password
correct-horse-battery-staple

@ security find-identity
  1) 4F2A9C1E7B3D8A6F0E5C2B9D1A7F3E8C6B4D2A90 "Apple Development: you@example.com (AB12CD34EF)"
     1 valid identities found

@ security list-keychains
    "/Users/you/Library/Keychains/login.keychain-db"
    "/Library/Keychains/System.keychain"

@ security
! Updates the keychain. Nothing prints.

@ codesign -dv
Executable=/Applications/Safari.app/Contents/MacOS/Safari
Identifier=com.apple.Safari
Authority=Software Signing
Authority=Apple Code Signing Certification Authority
Authority=Apple Root CA

@ codesign --verify
! Checks the signature. Nothing prints when it is valid.

@ codesign
MyApp.app: replacing existing signature

@ spctl --status
assessments enabled

@ spctl -a
/Applications/MyApp.app: accepted
source=Notarized Developer ID

@ csrutil status
System Integrity Protection status: enabled.

@ csrutil authenticated-root status
Authenticated Root status: enabled

@ tccutil
Successfully reset the permission.

@ mount
/dev/disk1s5s1 on / (apfs, sealed, local, read-only, journaled)
devfs on /dev (devfs, local, nobrowse)
/dev/disk1s1 on /System/Volumes/Data (apfs, local, journaled, nobrowse)
/dev/disk2s1 on /Volumes/Backup (apfs, local, nodev, nosuid, journaled)

@ mount -t smbfs
//ana@files.local/shared on /Volumes/shared (smbfs, nodev, nosuid)

@ umount
! Detaches the disk. Nothing prints.

@ dd
10+0 records in
10+0 records out
10485760 bytes transferred in 0.012 secs (873813333 bytes/sec)

@ fsck_apfs
** Checking the container superblock.
** Checking the object map.
** Checking the volume superblock.
** The volume /dev/disk2s1 appears to be OK.

@ osascript
! Runs the script. The app shows the result.

@ osascript -e URL
https://www.apple.com/

@ pbpaste
The quick brown fox jumps over the lazy dog.

@ pbpaste -Prefer
The quick brown fox jumps over the lazy dog.

@ shortcuts list
Resize Images
Morning Briefing
New Note With Date

@ shortcuts
! Runs the shortcut.

@ qlmanage
Testing Quick Look preview with files:
	report.pdf

@ qlmanage -r
qlmanage: resetting quicklookd

@ mdimport -L
Paths: id(501) (
    "/System/Library/Spotlight/PDF.mdimporter",
    "/System/Library/Spotlight/Image.mdimporter"
)

@ mdimport
! Indexes the files. Little or nothing prints.

@ afplay
! Plays the sound. Nothing prints.

@ afconvert
! Writes the converted file. Nothing prints.

@ pkgutil --pkgs
com.apple.pkg.CLTools_Executables
com.apple.pkg.Safari
org.python.Python.PythonFramework-3.13

@ pkgutil --files
usr/local/bin/tool
usr/local/share/man/man1/tool.1

@ pkgutil --file-info
volume: /
path: /usr/local/bin/tool
pkgid: com.example.pkg

@ pkgutil --check-signature
Package "installer.pkg":
   Status: signed by a developer certificate issued by Apple

@ pkgutil --payload-files
./usr/local/bin/tool

@ installer
installer: Package name is Example Tool
installer: Installing at base path /
installer: The install was successful.

@ installer -pkginfo
Example Tool 2.4.1

@ xcode-select -p
/Applications/Xcode.app/Contents/Developer

@ xcode-select --install
xcode-select: note: install requested for command line developer tools

@ xcode-select
! Changes which Xcode is used. Nothing prints.

@ xcrun --find
/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang

@ xcrun --show-sdk-path
/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/SDKs/iPhoneSimulator.sdk

@ xcrun simctl list
-- iOS 26.5 --
    iPhone 17 Pro (A1B2C3D4) (Booted)
    iPad Air (E5F6A7B8) (Shutdown)

@ xcrun simctl
! Controls the Simulator. Nothing prints.

@ xcodebuild -list
Information about project "MyApp":
    Targets:
        MyApp
    Schemes:
        MyApp

@ xcodebuild -version
Xcode 26.5
Build version 17F42

@ xcodebuild -showsdks
macOS SDKs:
	macOS 26.5                    	-sdk macosx26.5

@ xcodebuild
** BUILD SUCCEEDED **

@ clang
! Compiles the program. Nothing prints when there are no problems.

@ clang -Wall
main.c:3:7: warning: unused variable 'x' [-Wunused-variable]
1 warning generated.

@ lldb
(lldb) target create "./program"
Current executable set to './program' (x86_64).
(lldb)

@ lldb -b
* thread #1, stop reason = EXC_BAD_ACCESS
  * frame #0: program`main at main.c:5

@ python3 --version
Python 3.13.1

@ python3 -c
1024

@ python3 -m http.server
Serving HTTP on :: port 8000 (http://[::]:8000/) ...

@ python3 -m json.tool
{
    "name": "atlas",
    "ok": true
}

@ python3 -m venv
! Creates the environment and switches into it.

@ python3 -m pip install
Successfully installed package-1.0.0

@ python3
! Runs the script.

@ perl
buy oat milk
call the bank

@ perl -v
This is perl 5, version 34, subversion 1

@ sqlite3 .tables
orders    products  users

@ sqlite3 .schema
CREATE TABLE users (id INTEGER PRIMARY KEY, name TEXT, role TEXT);

@ sqlite3 -header -column
id  name  role
--  ----  -----
1   ana   admin
2   ben   staff

@ sqlite3 -header -csv
id,name,role
1,ana,admin
2,ben,staff

@ sqlite3
! Changes the database. Nothing prints.

@ crontab -l
0 9 * * * /Users/you/bin/backup.sh
*/15 * * * * /usr/local/bin/check-mail

@ crontab
! Installs the new schedule. Nothing prints.

@ at
job 3 at Thu Dec 10 21:00:00 2026

@ atq
3	Thu Dec 10 21:00:00 2026

@ atrm
! Cancels the job. Nothing prints.

@ man -f
ls(1)                    - list directory contents

@ man -k
bzip2(1)                 - a block-sorting file compressor
gzip(1)                  - compression/decompression tool using Lempel-Ziv coding
xz(1)                    - Compress or decompress .xz and .lzma files

@ man
LS(1)                   General Commands Manual                   LS(1)

NAME
     ls - list directory contents

@ apropos
passwd(1)                - modify a user's password
security(1)              - command line interface to keychains

@ cd
! Changes the current folder. Nothing prints.

@ cd -
~/work

@ alias
ll='ls -lah'
gs='git status'
..='cd ..'

@ alias -g
! Saves the alias. Nothing prints.

@ unalias
! Removes the alias. Nothing prints.

@ export
! Sets the variable. Nothing prints.

@ export -p
export EDITOR=vim
export HOME=/Users/you
export PATH=/usr/local/bin:/usr/bin:/bin

@ unset
! Removes it. Nothing prints.

@ set
HOME=/Users/you
PWD=/Users/you/work
SHELL=/bin/zsh

@ set -o
noerrexit             off
noxtrace              off
nopipefail            off

@ set -x
! Changes how the shell behaves. Nothing prints.

@ setopt
autocd
histignoredups
interactive
sharehistory

@ unsetopt
! Turns the option off. Nothing prints.

@ source
! Runs the file in this shell. Nothing prints unless the file does.

@ history
  501  cd ~/work
  502  ls -lah
  503  git status
  504  vim notes.txt

@ history -i
  501  2026-12-10 08:55  cd ~/work
  502  2026-12-10 08:56  ls -lah
  503  2026-12-10 09:02  git status

@ !!
git status

@ type
ls is /bin/ls

@ type -a
python3 is /opt/homebrew/bin/python3
python3 is /usr/bin/python3

@ type -w
cd: builtin

@ whence
/usr/bin/git

@ whence -v
cd is a shell builtin

@ whence -a
/opt/homebrew/bin/python3
/usr/bin/python3

@ read
! Waits for you to type, then saves it in the variable.

@ while
buy milk
call the bank

@ test
! Prints nothing itself. The next command runs only if the test is true.

@ [[
! Prints nothing itself. The next command runs only if the test is true.

@ jobs
[1]  - running    python3 -m http.server
[2]  + suspended  vim notes.txt

@ jobs -l
[1]  - 4388 running    python3 -m http.server
[2]  + 5231 suspended  vim notes.txt

@ fg
[2]  - continued  vim notes.txt

@ bg
[1]  + continued  sleep 600

@ disown
! The shell forgets the job. It keeps running.

@ wait
! Waits until the jobs finish. Nothing prints.

@ trap
! Sets what happens on that signal. Nothing prints.

@ pushd
~/projects/atlas ~/work

@ popd
~/work

@ dirs
~/projects/atlas ~/work ~/Downloads

@ dirs -v
0	~/projects/atlas
1	~/work
2	~/Downloads

@ sudo -k
! Forgets your password, so the next sudo asks again.

@ nl -b a
     1	buy milk
     2	
     3	call the bank

@ nl -n rz
001	buy milk
002	call the bank

@ nl -s
     1: buy milk
     2: call the bank

@ seq -w
01
02
03
04
05
06
07
08
09
10

@ pgrep -fl
4213 node server.js

@ pgrep -n
4213

@ pkill -I
kill 4213 node server.js? y

@ ls -lO
-rw-r--r--  1 you  staff  hidden  68 Dec  3 08:55 notes.txt

@ ioreg -l
    | |   "IOPlatformSerialNumber" = "C02XXXXXXXXX"
    | |   "model" = <"MacBookPro16,1">

@ eval
Agent pid 5121

"""#
}
