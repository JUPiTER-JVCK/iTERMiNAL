import Foundation

extension CommandCenterCurated {
    // swiftlint:disable line_length
    static let text = #"""
    # --- git -----------------------------------------------------------------
    prog git | Distributed version control
    use git <command> [<args>]
    use git -C <path> <command>
    tags vcs source-control repository github

    sec Start
    ? Create a repository in the current folder
    $ git init
    ~ new repo initialise
    ? Clone a repository
    $ git clone {{url}}
    ~ download checkout copy
    ? Clone only the latest snapshot, without the history
    $ git clone --depth 1 {{url}}
    ~ shallow fast small

    sec Status and staging
    ? Show what has changed
    $ git status
    ? Show changes that are not staged yet
    $ git diff
    ~ what changed unstaged
    ? Show changes that are staged for the next commit
    $ git diff --staged
    ~ cached index
    ? Stage a file
    $ git add {{file}}
    ~ track include
    ? Stage everything, including deletions
    $ git add -A
    ~ all
    ? Choose which hunks to stage
    $ git add -p
    ~ patch interactive partial

    sec Commit
    ? Commit what is staged
    $ git commit -m "{{message}}"
    ~ save record
    ? Stage every tracked file that changed and commit
    $ git commit -am "{{message}}"
    ? Change the message of the last commit
    $ git commit --amend
    ~ edit fix rewrite
    ? Add staged changes to the last commit, keeping its message
    $ git commit --amend --no-edit
    ~ forgot missed file

    sec Branches
    ? List branches
    $ git branch
    ? List local and remote branches
    $ git branch -a
    ? Create a branch and switch to it
    $ git switch -c {{branch}}
    ~ new checkout
    ? Switch to a branch
    $ git switch {{branch}}
    ~ checkout change
    ? Rename the current branch
    $ git branch -m {{new_name}}
    ~ move
    ? Delete a branch that has been merged
    $ git branch -d {{branch}}
    ~ remove
    ? Delete a branch even if it has not been merged
    $ git branch -D {{branch}}
    ~ remove force

    sec Remotes
    ? List the remotes and their URLs
    $ git remote -v
    ? Download everything from the remotes, and forget deleted branches
    $ git fetch --all --prune
    ~ update
    ? Pull and rebase your commits on top
    $ git pull --rebase
    ~ update sync
    ? Push a new branch and remember where it goes
    $ git push -u origin {{branch}}
    ~ publish upload upstream
    ? Force-push, but not over work you have not seen
    $ git push --force-with-lease
    ~ overwrite safe
    ? Delete a branch on the remote
    $ git push origin --delete {{branch}}
    ~ remove

    sec Undo
    ? Undo the last commit, keeping its changes staged
    $ git reset --soft HEAD~1
    ~ uncommit rollback revert
    ? Undo the last commit and throw its changes away
    $ git reset --hard HEAD~1
    ~ uncommit discard delete destroy
    ? Discard the changes to a file
    $ git restore {{file}}
    ~ undo revert checkout
    ? Unstage a file, keeping its changes
    $ git restore --staged {{file}}
    ~ undo reset remove
    ? Make a new commit that undoes an earlier one
    $ git revert {{commit}}
    ~ undo rollback
    ? Take a file back as it was in an earlier commit
    $ git restore --source {{commit}} {{file}}
    ~ checkout old version
    ? Delete untracked files and folders
    $ git clean -fd
    ~ remove untracked cleanup
    ? Show where HEAD has been, to find a lost commit
    $ git reflog
    ~ recover lost history

    sec History
    ? Show the history, one line per commit
    $ git log --oneline
    ~ short compact
    ? Show the history as a graph of branches
    $ git log --oneline --graph --decorate --all
    ~ tree visual
    ? Show the history of one file, with the changes
    $ git log -p {{file}}
    ? Show who last changed each line of a file
    $ git blame {{file}}
    ~ author
    ? Show one commit
    $ git show {{commit}}
    ? Find commits that added or removed some text
    $ git log -S "{{text}}"
    ~ search pickaxe
    ? Find the commit that introduced a bug
    $ git bisect start
    ~ binary search broke

    sec Merge and rebase
    ? Merge a branch into the current one
    $ git merge {{branch}}
    ? Replay your commits on top of another branch
    $ git rebase {{branch}}
    ? Rewrite the last few commits
    $ git rebase -i HEAD~{{3}}
    ~ squash reorder edit interactive
    ? Apply one commit from another branch
    $ git cherry-pick {{commit}}
    ~ copy pick
    ? Give up on a merge in progress
    $ git merge --abort
    ~ cancel stop undo

    sec Stash
    ? Set uncommitted changes aside
    $ git stash
    ~ shelve save temporarily
    ? Bring back the stashed changes
    $ git stash pop
    ~ restore apply
    ? List the stashes
    $ git stash list

    sec Tags and settings
    ? Tag the current commit
    $ git tag {{name}}
    ~ release version
    ? Push the tags to the remote
    $ git push --tags
    ? Set the name used in your commits
    $ git config --global user.name "{{name}}"
    ~ author identity

    # --- ls ------------------------------------------------------------------
    prog ls | List the files in a folder
    use ls [options] [file ...]
    tags list dir directory
    ? List all files, including hidden ones, with details
    $ ls -la
    ~ show everything dotfiles
    ? List with sizes in KB, MB or GB
    $ ls -lh
    ~ human readable size
    ? List the newest files first
    $ ls -lt
    ~ recent modified sort by date
    ? List the oldest files first
    $ ls -ltr
    ~ sort by date reverse
    ? List the biggest files first
    $ ls -lhS
    ~ largest size sort
    ? List only the folders
    $ ls -d */
    ~ directories
    ? List a folder and everything under it
    $ ls -R {{folder}}
    ~ recursive tree
    ? List one name per line
    $ ls -1
    ? List with colours
    $ ls -G
    ~ colour color

    # --- cp ------------------------------------------------------------------
    prog cp | Copy files and folders
    use cp [options] source target
    use cp [options] source ... directory
    tags copy duplicate
    ? Copy a file
    $ cp {{source}} {{target}}
    ? Copy a folder and everything in it
    $ cp -R {{folder}} {{target}}
    ~ recursive directory
    ? Copy a file into a folder
    $ cp {{file}} {{folder}}/
    ? Ask before overwriting
    $ cp -i {{source}} {{target}}
    ~ prompt confirm
    ? Never overwrite an existing file
    $ cp -n {{source}} {{target}}
    ~ no clobber keep
    ? Copy and keep the dates and permissions
    $ cp -p {{source}} {{target}}
    ~ preserve timestamps metadata
    ? Copy instantly with APFS cloning, using no extra space
    $ cp -c {{source}} {{target}}
    ~ clone copy on write fast
    ? Copy several files into a folder
    $ cp {{file1}} {{file2}} {{folder}}/

    # --- mv ------------------------------------------------------------------
    prog mv | Move or rename files and folders
    use mv [options] source target
    use mv [options] source ... directory
    tags move rename
    ? Rename a file or folder
    $ mv {{old_name}} {{new_name}}
    ~ change name
    ? Move a file into a folder
    $ mv {{file}} {{folder}}/
    ? Move several files into a folder
    $ mv {{file1}} {{file2}} {{folder}}/
    ? Ask before overwriting
    $ mv -i {{source}} {{target}}
    ~ prompt confirm
    ? Never overwrite an existing file
    $ mv -n {{source}} {{target}}
    ~ no clobber keep
    ? Say what was moved
    $ mv -v {{source}} {{target}}
    ~ verbose

    # --- rm ------------------------------------------------------------------
    prog rm | Delete files and folders
    use rm [options] file ...
    tags delete remove erase
    ? Delete a file
    $ rm {{file}}
    ~ remove erase
    ? Delete a folder and everything in it
    $ rm -r {{folder}}
    ~ remove directory recursive
    ? Delete a folder without asking, whatever is in it
    $ rm -rf {{folder}}
    ~ force remove directory recursive
    ? Ask before deleting each file
    $ rm -i {{file}}
    ~ prompt confirm
    ? Delete an empty folder
    $ rm -d {{folder}}
    ~ rmdir remove directory
    ? Say what was deleted
    $ rm -v {{file}}
    ~ verbose
    ? Move a file to the Trash instead of deleting it
    $ osascript -e 'tell application "Finder" to delete POSIX file "{{path}}"'
    ~ recycle bin undo safe

    # --- mkdir ---------------------------------------------------------------
    prog mkdir | Make folders
    use mkdir [options] directory ...
    tags make create directory folder
    ? Create a folder
    $ mkdir {{folder}}
    ~ new directory
    ? Create a folder and any parents that are missing
    $ mkdir -p {{path/to/folder}}
    ~ nested deep parents
    ? Create several folders at once
    $ mkdir -p {{project}}/{src,tests,docs}
    ~ multiple tree structure
    ? Create a folder with set permissions
    $ mkdir -m 700 {{folder}}
    ~ mode private
    ? Say what was created
    $ mkdir -v {{folder}}
    ~ verbose

    # --- ln ------------------------------------------------------------------
    prog ln | Make links between files
    use ln [options] target link
    tags link symlink shortcut alias
    ? Make a symbolic link
    $ ln -s {{target}} {{link}}
    ~ symlink shortcut alias
    ? Make a symbolic link, replacing one that exists
    $ ln -sf {{target}} {{link}}
    ~ overwrite update force
    ? Make a hard link
    $ ln {{target}} {{link}}
    ? Show where a symbolic link points
    $ readlink {{link}}
    ~ target resolve

    # --- cat -----------------------------------------------------------------
    prog cat | Print files
    use cat [options] [file ...]
    tags show print display concatenate
    ? Print a file
    $ cat {{file}}
    ~ show display contents read
    ? Print a file with line numbers
    $ cat -n {{file}}
    ~ number
    ? Join files into one
    $ cat {{file1}} {{file2}} > {{combined}}
    ~ merge concatenate combine
    ? Write what you type into a file, until Ctrl-D
    $ cat > {{file}}
    ~ create make new
    ? Show tabs and line ends
    $ cat -et {{file}}
    ~ invisible whitespace characters
    ? Squeeze runs of blank lines into one
    $ cat -s {{file}}

    # --- head ----------------------------------------------------------------
    prog head | Print the start of a file
    use head [-n lines | -c bytes] [file ...]
    tags first top beginning
    ? Print the first 10 lines
    $ head {{file}}
    ~ top beginning
    ? Print the first lines, as many as you say
    $ head -n {{20}} {{file}}
    ? Print the first bytes
    $ head -c {{100}} {{file}}
    ? Show only the first lines of a command's output
    $ {{command}} | head -n {{5}}
    ~ limit pipe

    # --- tail ----------------------------------------------------------------
    prog tail | Print the end of a file
    use tail [-F | -f | -r] [-n lines] [file ...]
    tags last end bottom log
    ? Print the last 10 lines
    $ tail {{file}}
    ~ end bottom
    ? Print the last lines, as many as you say
    $ tail -n {{20}} {{file}}
    ? Follow a file as it grows
    $ tail -f {{file}}
    ~ watch live log stream
    ? Follow a file, even if it is replaced or rotated
    $ tail -F {{file}}
    ~ log rotation
    ? Print a file from its second line on
    $ tail -n +2 {{file}}
    ~ skip header first line
    ? Print a file backwards, last line first
    $ tail -r {{file}}
    ~ reverse

    # --- wc ------------------------------------------------------------------
    prog wc | Count lines, words and bytes
    use wc [-clmw] [file ...]
    tags count length size
    ? Count the lines in a file
    $ wc -l {{file}}
    ~ number of lines
    ? Count the words in a file
    $ wc -w {{file}}
    ? Count the bytes in a file
    $ wc -c {{file}}
    ~ size
    ? Count the lines a command prints
    $ {{command}} | wc -l
    ~ how many results pipe
    ? Show lines, words and bytes together
    $ wc {{file}}

    # --- sort ----------------------------------------------------------------
    prog sort | Sort lines of text
    use sort [options] [file ...]
    tags order arrange
    ? Sort a file
    $ sort {{file}}
    ~ alphabetical order
    ? Sort backwards
    $ sort -r {{file}}
    ~ reverse descending
    ? Sort numbers by value
    $ sort -n {{file}}
    ~ numeric
    ? Sort sizes like 2K and 1G
    $ sort -h {{file}}
    ~ human readable numbers
    ? Sort and drop repeated lines
    $ sort -u {{file}}
    ~ unique duplicates remove
    ? Sort by the second column
    $ sort -k 2 {{file}}
    ~ field column key
    ? Sort a CSV by its third field
    $ sort -t, -k3 {{file.csv}}
    ~ delimiter comma separated
    ? Count how often each line appears, most common first
    $ sort {{file}} | uniq -c | sort -rn
    ~ frequency duplicates occurrences histogram

    # --- diff ----------------------------------------------------------------
    prog diff | Compare files and folders
    use diff [options] file1 file2
    tags compare difference changes
    ? Show how two files differ
    $ diff {{file1}} {{file2}}
    ~ compare changes
    ? Show the differences in the format patches use
    $ diff -u {{file1}} {{file2}}
    ~ unified patch
    ? Compare two folders
    $ diff -r {{folder1}} {{folder2}}
    ~ directories recursive
    ? Only say whether two files differ
    $ diff -q {{file1}} {{file2}}
    ~ same identical brief
    ? Show two files side by side
    $ diff -y {{file1}} {{file2}}
    ~ columns
    ? Ignore whitespace
    $ diff -w {{file1}} {{file2}}
    ~ spaces
    ? Compare the output of two commands
    $ diff <({{command1}}) <({{command2}})
    ~ process substitution

    # --- grep ----------------------------------------------------------------
    prog grep | Search text for a pattern
    use grep [options] pattern [file ...]
    tags search find text regex
    ? Find lines containing some text in a file
    $ grep "{{text}}" {{file}}
    ~ search match
    ? Search every file in a folder
    $ grep -r "{{text}}" {{folder}}
    ~ recursive find in files directory
    ? Search recursively and show line numbers
    $ grep -rn "{{text}}" {{folder}}
    ~ where location
    ? Search without caring about case
    $ grep -i "{{text}}" {{file}}
    ~ case insensitive
    ? Show the lines that do not match
    $ grep -v "{{text}}" {{file}}
    ~ exclude invert without
    ? Match whole words only
    $ grep -w "{{word}}" {{file}}
    ? Search for a regular expression with alternatives
    $ grep -E "{{one|two}}" {{file}}
    ~ regex extended or
    ? Search for text that looks like a pattern, literally
    $ grep -F "{{text}}" {{file}}
    ~ fixed string no regex
    ? Show lines around each match
    $ grep -C {{3}} "{{text}}" {{file}}
    ~ context before after
    ? Print only the matching part
    $ grep -o "{{pattern}}" {{file}}
    ~ extract
    ? List the files that contain a match
    $ grep -rl "{{text}}" {{folder}}
    ~ filenames only
    ? Count the matching lines
    $ grep -c "{{text}}" {{file}}
    ~ how many
    ? Search only files with a given extension
    $ grep -r --include="*.{{ext}}" "{{text}}" {{folder}}
    ~ file type filter
    ? Filter a command's output
    $ {{command}} | grep "{{text}}"
    ~ pipe

    # --- sed -----------------------------------------------------------------
    prog sed | Edit text as it streams through
    use sed [options] 'command' [file ...]
    tags replace substitute edit stream
    ? Replace text and print the result
    $ sed 's/{{old}}/{{new}}/g' {{file}}
    ~ substitute find and replace
    ? Replace text in the file itself (macOS needs the empty quotes)
    $ sed -i '' 's/{{old}}/{{new}}/g' {{file}}
    ~ in place edit substitute find and replace
    ? Print one line of a file
    $ sed -n '{{5}}p' {{file}}
    ~ show specific line number
    ? Print a range of lines
    $ sed -n '{{10}},{{20}}p' {{file}}
    ~ show lines between
    ? Delete the lines that match
    $ sed '/{{pattern}}/d' {{file}}
    ~ remove lines containing
    ? Delete one line from the file itself
    $ sed -i '' '{{3}}d' {{file}}
    ~ remove line number in place
    ? Remove trailing spaces from every line
    $ sed 's/[[:space:]]*$//' {{file}}
    ~ trim whitespace strip
    ? Use extended regular expressions
    $ sed -E 's/({{group}})/[\1]/' {{file}}
    ~ regex capture groups

    # --- find ----------------------------------------------------------------
    prog find | Search for files in a folder tree
    use find [path ...] [expression]
    tags search locate files
    ? Find files by name
    $ find {{folder}} -name "{{*.txt}}"
    ~ search locate filename
    ? Find files by name, ignoring case
    $ find {{folder}} -iname "{{*.txt}}"
    ~ case insensitive
    ? Find only files
    $ find {{folder}} -type f
    ~ no directories
    ? Find only folders
    $ find {{folder}} -type d -name "{{name}}"
    ~ directories
    ? Find files bigger than 100 MB
    $ find {{folder}} -type f -size +100M
    ~ large big huge size
    ? Find files changed in the last day
    $ find {{folder}} -type f -mtime -1
    ~ recent modified today yesterday
    ? Find files changed in the last half hour
    $ find {{folder}} -type f -mmin -30
    ~ recent minutes
    ? Find files newer than another file
    $ find {{folder}} -newer {{file}}
    ~ modified after
    ? Find empty files and folders
    $ find {{folder}} -empty
    ~ blank
    ? Look only in this folder, not below it
    $ find {{folder}} -maxdepth 1 -type f
    ~ depth shallow non recursive
    ? Run a command on every match
    $ find {{folder}} -name "{{*.log}}" -exec {{command}} {} +
    ~ for each apply
    ? Delete the files that match
    $ find {{folder}} -name "{{*.tmp}}" -delete
    ~ remove cleanup

    # --- tar -----------------------------------------------------------------
    prog tar | Make and unpack archives
    use tar -c [-z | -j | -J] -f archive file ...
    use tar -x [-f archive] [-C directory]
    tags archive compress extract tarball gzip
    ? Compress a folder into a .tar.gz
    $ tar -czf {{archive.tar.gz}} {{folder}}
    ~ zip pack gzip create
    ? Unpack a .tar.gz
    $ tar -xzf {{archive.tar.gz}}
    ~ extract unzip decompress untar
    ? Unpack an archive into a folder
    $ tar -xf {{archive.tar}} -C {{folder}}
    ~ extract destination
    ? List what is in an archive
    $ tar -tf {{archive.tar.gz}}
    ~ contents show without extracting
    ? Make an archive without compressing it
    $ tar -cf {{archive.tar}} {{folder}}
    ? Compress with bzip2
    $ tar -cjf {{archive.tar.bz2}} {{folder}}
    ? Compress with xz
    $ tar -cJf {{archive.tar.xz}} {{folder}}
    ? Unpack just one file from an archive
    $ tar -xzf {{archive.tar.gz}} {{path/in/archive}}
    ~ extract single
    ? Leave some files out of an archive
    $ tar -czf {{archive.tar.gz}} --exclude="{{*.log}}" {{folder}}
    ~ ignore skip
    ? Make an archive without the hidden ._ files macOS adds
    $ COPYFILE_DISABLE=1 tar -czf {{archive.tar.gz}} {{folder}}
    ~ appledouble metadata resource fork

    # --- unzip ---------------------------------------------------------------
    prog unzip | Unpack .zip files
    use unzip [options] archive [file ...] [-d directory]
    tags extract decompress zip
    ? Unpack a .zip here
    $ unzip {{archive.zip}}
    ~ extract decompress
    ? Unpack a .zip into a folder
    $ unzip {{archive.zip}} -d {{folder}}
    ~ extract destination
    ? List what is in a .zip
    $ unzip -l {{archive.zip}}
    ~ contents show without extracting
    ? Unpack one file from a .zip
    $ unzip {{archive.zip}} "{{path/in/archive}}"
    ~ extract single
    ? Unpack, overwriting files without asking
    $ unzip -o {{archive.zip}}
    ~ replace force
    ? Unpack quietly
    $ unzip -q {{archive.zip}}
    ~ silent

    # --- zip -----------------------------------------------------------------
    prog zip | Make .zip archives
    use zip [options] archive file ...
    tags compress archive pack
    ? Compress a folder into a .zip
    $ zip -r {{archive.zip}} {{folder}}
    ~ archive pack compress directory
    ? Compress some files into a .zip
    $ zip {{archive.zip}} {{file1}} {{file2}}
    ~ archive pack
    ? Compress a folder, leaving out .DS_Store files
    $ zip -r {{archive.zip}} {{folder}} -x "*.DS_Store"
    ~ exclude ignore
    ? Make a .zip protected by a password
    $ zip -er {{archive.zip}} {{folder}}
    ~ encrypt secure
    ? Add or update files in an existing .zip
    $ zip -u {{archive.zip}} {{file}}
    ~ append modify
    ? Remove a file from a .zip
    $ zip -d {{archive.zip}} "{{file}}"
    ~ delete

    # --- du ------------------------------------------------------------------
    prog du | Show how much disk space files use
    use du [options] [file ...]
    tags disk usage size space
    ? Show the total size of a folder
    $ du -sh {{folder}}
    ~ how big space used
    ? Show the size of everything in this folder
    $ du -sh *
    ~ each item
    ? Show the biggest items in this folder first
    $ du -sh * | sort -rh
    ~ largest heavy space hogs
    ? Show sizes one level down
    $ du -h -d 1 {{folder}}
    ~ depth subfolders
    ? Find the 20 biggest files and folders
    $ du -ah {{folder}} | sort -rh | head -n 20
    ~ largest big space hogs
    ? Show sizes in kilobytes
    $ du -sk {{folder}}
    ? Show the grand total as well
    $ du -ch {{file1}} {{file2}}
    ~ sum

    # --- df ------------------------------------------------------------------
    prog df | Show free disk space
    use df [options] [file ...]
    tags disk space free storage
    ? Show free space on every disk
    $ df -h
    ~ storage capacity available
    ? Show free space on the disk holding a path
    $ df -h {{path}}
    ~ which disk
    ? Show only local disks
    $ df -hl
    ~ no network
    ? Show inode use
    $ df -i
    ~ files count
    ? Show sizes in powers of 1000, like Finder does
    $ df -H
    ~ decimal

    # --- jq ------------------------------------------------------------------
    prog jq | Query and reshape JSON
    use jq [options] filter [file ...]
    tags json parse query
    ? Pretty-print JSON
    $ jq . {{file.json}}
    ~ format indent beautify
    ? Print one field
    $ jq '.{{key}}' {{file.json}}
    ~ get extract value
    ? Print a field as plain text, without quotes
    $ jq -r '.{{key}}' {{file.json}}
    ~ raw string unquote
    ? Print every item of an array
    $ jq '.[]' {{file.json}}
    ~ iterate each
    ? Print one field of every item in an array
    $ jq '.[].{{key}}' {{file.json}}
    ~ map pluck extract
    ? Keep the items where a field has a value
    $ jq '.[] | select(.{{key}} == "{{value}}")' {{file.json}}
    ~ filter where
    ? Count the items in an array
    $ jq 'length' {{file.json}}
    ~ how many size
    ? List the keys of an object
    $ jq 'keys' {{file.json}}
    ~ fields properties
    ? Print JSON on one line
    $ jq -c . {{file.json}}
    ~ compact minify
    ? Format the JSON a command prints
    $ {{command}} | jq .
    ~ pipe pretty

    # --- curl ----------------------------------------------------------------
    prog curl | Transfer data from or to a URL
    use curl [options] url ...
    tags http request download api fetch
    ? Fetch a URL and print it
    $ curl {{url}}
    ~ get request
    ? Save the response to a file
    $ curl -o {{file}} {{url}}
    ~ download output
    ? Download a file under its own name
    $ curl -O {{url}}
    ~ download
    ? Follow redirects
    $ curl -L {{url}}
    ~ location
    ? Show only the response headers
    $ curl -I {{url}}
    ~ head status
    ? Show only the HTTP status code
    $ curl -s -o /dev/null -w "%{http_code}\n" {{url}}
    ~ response code status check up
    ? Send JSON with a POST
    $ curl -X POST -H "Content-Type: application/json" -d '{{json}}' {{url}}
    ~ api request body
    ? Send a form field with a POST
    $ curl -d "{{name}}={{value}}" {{url}}
    ~ form data post
    ? Call an API with a bearer token
    $ curl -H "Authorization: Bearer {{token}}" {{url}}
    ~ authentication auth header
    ? Upload a file
    $ curl -F "file=@{{path}}" {{url}}
    ~ multipart form post
    ? Resume an interrupted download
    $ curl -C - -O {{url}}
    ~ continue
    ? Show the whole conversation with the server
    $ curl -v {{url}}
    ~ debug verbose headers
    ? Fetch quietly, failing on errors
    $ curl -fsSL {{url}}
    ~ silent script install

    # --- ssh -----------------------------------------------------------------
    prog ssh | Log in to another machine securely
    use ssh [options] [user@]host [command]
    tags remote login server shell
    ? Log in to a server
    $ ssh {{user}}@{{host}}
    ~ connect remote
    ? Log in on a different port
    $ ssh -p {{port}} {{user}}@{{host}}
    ? Log in with a particular key
    $ ssh -i {{~/.ssh/key}} {{user}}@{{host}}
    ~ identity private key
    ? Run one command on a server and come back
    $ ssh {{user}}@{{host}} "{{command}}"
    ~ remote execute
    ? Reach a server through another one
    $ ssh -J {{jump_host}} {{user}}@{{host}}
    ~ bastion proxy jump hop
    ? Forward a local port to a port on the server
    $ ssh -L {{8080}}:localhost:{{80}} {{user}}@{{host}}
    ~ tunnel port forward local
    ? Make a port on the server reach back to this Mac
    $ ssh -R {{8080}}:localhost:{{3000}} {{user}}@{{host}}
    ~ tunnel reverse remote forward
    ? Use the server as a SOCKS proxy
    $ ssh -D {{1080}} {{user}}@{{host}}
    ~ tunnel proxy
    ? Keep a tunnel open in the background
    $ ssh -fN -L {{8080}}:localhost:{{80}} {{user}}@{{host}}
    ~ background daemon
    ? Pass your keys along to the server
    $ ssh -A {{user}}@{{host}}
    ~ agent forwarding
    ? Show what ssh is doing, to find out why a login fails
    $ ssh -v {{user}}@{{host}}
    ~ debug troubleshoot verbose

    # --- scp -----------------------------------------------------------------
    prog scp | Copy files to or from another machine
    use scp [options] source ... target
    tags copy upload download remote transfer
    ? Upload a file
    $ scp {{file}} {{user}}@{{host}}:{{remote_path}}
    ~ send copy to server
    ? Download a file
    $ scp {{user}}@{{host}}:{{remote_file}} {{local_path}}
    ~ get copy from server
    ? Upload a folder
    $ scp -r {{folder}} {{user}}@{{host}}:{{remote_path}}
    ~ recursive directory
    ? Download a folder
    $ scp -r {{user}}@{{host}}:{{remote_folder}} {{local_path}}
    ~ recursive directory
    ? Copy using a different port
    $ scp -P {{port}} {{file}} {{user}}@{{host}}:{{remote_path}}
    ? Copy using a particular key
    $ scp -i {{~/.ssh/key}} {{file}} {{user}}@{{host}}:{{remote_path}}
    ~ identity
    ? Copy between two servers
    $ scp {{user1}}@{{host1}}:{{file}} {{user2}}@{{host2}}:{{path}}
    ~ remote to remote
    ? Compress while copying
    $ scp -C {{file}} {{user}}@{{host}}:{{remote_path}}
    ~ faster slow connection

    # --- ssh-keygen ----------------------------------------------------------
    prog ssh-keygen | Make and manage SSH keys
    use ssh-keygen [-t type] [-C comment] [-f file]
    tags key ssh identity ssh-add ssh-copy-id
    ? Make a new key
    $ ssh-keygen -t ed25519 -C "{{email}}"
    ~ generate create new ssh key pair
    ? Make an RSA key, for servers that do not take ed25519
    $ ssh-keygen -t rsa -b 4096 -C "{{email}}"
    ~ generate old
    ? Add a key to the agent and the macOS Keychain
    $ ssh-add --apple-use-keychain {{~/.ssh/id_ed25519}}
    ~ remember passphrase load
    ? Put your public key on a server, so you can log in without a password
    $ ssh-copy-id {{user}}@{{host}}
    ~ authorize install passwordless
    ? Copy your public key to the clipboard
    $ pbcopy < {{~/.ssh/id_ed25519.pub}}
    ~ github paste
    ? Show a key's fingerprint
    $ ssh-keygen -lf {{key.pub}}
    ~ hash identify
    ? Print the public key for a private key
    $ ssh-keygen -y -f {{private_key}}
    ~ recover
    ? Change a key's passphrase
    $ ssh-keygen -p -f {{private_key}}
    ~ password
    ? Forget a server's key, after it was reinstalled
    $ ssh-keygen -R {{host}}
    ~ known_hosts changed warning remove
    ? List the keys the agent holds
    $ ssh-add -l
    ~ loaded

    # --- open ----------------------------------------------------------------
    prog open | Open files, folders and apps from the terminal
    use open [options] [file ...]
    tags macos finder launch
    ? Open a file with its usual app
    $ open {{file}}
    ~ launch default
    ? Open the current folder in Finder
    $ open .
    ~ show directory
    ? Open a file with a particular app
    $ open -a "{{App Name}}" {{file}}
    ~ application launch with
    ? Show a file in Finder, selected
    $ open -R {{file}}
    ~ reveal locate
    ? Open a web page in the default browser
    $ open {{https://example.com}}
    ~ url browser
    ? Open a file in TextEdit
    $ open -e {{file}}
    ~ text editor
    ? Open a file in the default text editor
    $ open -t {{file}}
    ~ edit
    ? Start a second copy of an app
    $ open -n -a "{{App Name}}"
    ~ new instance window
    ? Open an app without bringing it to the front
    $ open -g -a "{{App Name}}"
    ~ background

    # --- defaults ------------------------------------------------------------
    prog defaults | Read and write macOS preferences
    use defaults read [domain [key]]
    use defaults write domain key value
    tags macos settings preferences plist
    ? Read all of an app's preferences
    $ defaults read {{com.apple.finder}}
    ~ show settings domain
    ? Read one preference
    $ defaults read {{domain}} {{key}}
    ~ get value
    ? Set a true or false preference
    $ defaults write {{domain}} {{key}} -bool true
    ~ boolean turn on enable
    ? Set a text preference
    $ defaults write {{domain}} {{key}} -string "{{value}}"
    ~ change
    ? Set a number preference
    $ defaults write {{domain}} {{key}} -int {{1}}
    ~ integer change
    ? Reset a preference to its default
    $ defaults delete {{domain}} {{key}}
    ~ remove undo
    ? Find a preference by name or value
    $ defaults find {{text}}
    ~ search locate
    ? Show hidden files in Finder
    $ defaults write com.apple.finder AppleShowAllFiles -bool true && killall Finder
    ~ dotfiles reveal
    ? Hide the Dock until the pointer reaches it
    $ defaults write com.apple.dock autohide -bool true && killall Dock
    ~ auto hide
    ? Save screenshots to a particular folder
    $ defaults write com.apple.screencapture location {{~/Screenshots}} && killall SystemUIServer
    ~ screen capture destination
    ? Check whether the Mac is in dark mode
    $ defaults read -g AppleInterfaceStyle
    ~ appearance theme

    # --- make ----------------------------------------------------------------
    prog make | Build things from a Makefile
    use make [options] [target ...] [VAR=value]
    tags build compile target
    ? Build the default target
    $ make
    ~ compile
    ? Build a particular target
    $ make {{target}}
    ? Build using several cores
    $ make -j{{4}}
    ~ parallel faster jobs
    ? Show what would run, without running it
    $ make -n
    ~ dry run preview
    ? Rebuild everything, even what is up to date
    $ make -B
    ~ force always
    ? Run make in another folder
    $ make -C {{folder}}
    ~ directory
    ? Use a Makefile with another name
    $ make -f {{Makefile.other}}
    ~ file
    ? Set a variable for this run
    $ make {{VAR}}={{value}}
    ~ override define
    ? Keep going after an error
    $ make -k
    ~ continue ignore
    ? Remove the build products
    $ make clean
    ~ cleanup delete

    # --- swift ---------------------------------------------------------------
    prog swift | Build, run and test Swift code
    use swift build [options]
    use swift run [options] [target] [args]
    use swift test [options]
    tags swiftpm package spm
    ? Build the package
    $ swift build
    ~ compile
    ? Build with optimisations
    $ swift build -c release
    ~ optimise optimize production
    ? Run the package's executable
    $ swift run
    ~ start
    ? Run a particular executable, with arguments
    $ swift run {{target}} {{arguments}}
    ? Run the tests
    $ swift test
    ~ unit tests
    ? Run only some tests
    $ swift test --filter {{TestName}}
    ~ single one
    ? Start a new package in this folder
    $ swift package init --type {{executable}}
    ~ create new project
    ? Fetch the dependencies
    $ swift package resolve
    ~ install download
    ? Update the dependencies to their newest allowed versions
    $ swift package update
    ~ upgrade
    ? Delete the build products
    $ swift package clean
    ~ cleanup
    ? Show the installed Swift version
    $ swift --version
    ~ which

    # --- cargo ---------------------------------------------------------------
    prog cargo | Build and manage Rust projects
    use cargo <command> [options]
    tags rust crate package
    ? Start a new project
    $ cargo new {{name}}
    ~ create init
    ? Build the project
    $ cargo build
    ~ compile
    ? Build with optimisations
    $ cargo build --release
    ~ optimise optimize production
    ? Build and run
    $ cargo run
    ~ start
    ? Run the tests
    $ cargo test
    ~ unit
    ? Run only the tests with some text in their name
    $ cargo test {{name}}
    ~ single filter
    ? Check that it compiles, without building
    $ cargo check
    ~ fast errors
    ? Add a dependency
    $ cargo add {{crate}}
    ~ install package
    ? Update the dependencies
    $ cargo update
    ~ upgrade
    ? Format the code
    $ cargo fmt
    ~ rustfmt style
    ? Look for common mistakes
    $ cargo clippy
    ~ lint
    ? Install a program written in Rust
    $ cargo install {{crate}}
    ~ binary tool
    ? Build the docs and open them
    $ cargo doc --open
    ~ documentation
    ? Delete the build products
    $ cargo clean
    ~ cleanup

    # --- npm -----------------------------------------------------------------
    prog npm | Install and run JavaScript packages
    use npm <command> [options]
    tags node javascript package
    ? Start a new package.json
    $ npm init -y
    ~ create new project
    ? Install what package.json lists
    $ npm install
    ~ dependencies
    ? Install exactly what the lock file says
    $ npm ci
    ~ clean install reproducible ci
    ? Add a package
    $ npm install {{package}}
    ~ dependency
    ? Add a package for development only
    $ npm install -D {{package}}
    ~ dev dependency save-dev
    ? Install a package for the whole machine
    $ npm install -g {{package}}
    ~ global
    ? Remove a package
    $ npm uninstall {{package}}
    ~ delete
    ? Run a script from package.json
    $ npm run {{script}}
    ~ start
    ? List the scripts a project has
    $ npm run
    ~ available commands
    ? Run the tests
    $ npm test
    ? Show which packages are out of date
    $ npm outdated
    ~ old upgrade
    ? Update the packages
    $ npm update
    ~ upgrade
    ? List the packages you installed directly
    $ npm ls --depth=0
    ~ installed top level
    ? Fix known vulnerabilities
    $ npm audit fix
    ~ security
    ? Run a program from npm without installing it
    $ npx {{package}}
    ~ execute one off
    ? Show the versions of a package
    $ npm view {{package}} versions
    ~ available releases

    # --- brew ----------------------------------------------------------------
    prog brew | Install software with Homebrew
    use brew <command> [options] [formula]
    tags homebrew package install macos
    ? Install a program
    $ brew install {{formula}}
    ~ add get
    ? Install a Mac app
    $ brew install --cask {{app}}
    ~ gui application
    ? Remove a program
    $ brew uninstall {{formula}}
    ~ delete
    ? Look for a program
    $ brew search {{text}}
    ~ find available
    ? Show what a program is
    $ brew info {{formula}}
    ~ details version
    ? Fetch the newest list of what is available
    $ brew update
    ~ refresh
    ? Upgrade everything
    $ brew upgrade
    ~ update all
    ? Upgrade one program
    $ brew upgrade {{formula}}
    ~ update
    ? Show what is out of date
    $ brew outdated
    ~ old upgradable
    ? List what is installed
    $ brew list
    ~ show installed
    ? List only what you installed, not its dependencies
    $ brew leaves
    ~ top level
    ? Show what a program depends on
    $ brew deps --tree {{formula}}
    ~ dependencies
    ? Free disk space by removing old versions
    $ brew cleanup
    ~ clean space
    ? Remove dependencies nothing needs now
    $ brew autoremove
    ~ unused orphans
    ? List background services
    $ brew services list
    ~ daemons running
    ? Start a service now and at login
    $ brew services start {{formula}}
    ~ run daemon
    ? Check Homebrew for problems
    $ brew doctor
    ~ troubleshoot

    # --- docker --------------------------------------------------------------
    prog docker | Run programs in containers
    use docker <command> [options]
    use docker run [options] image [command]
    tags container image compose
    sec Containers
    ? List running containers
    $ docker ps
    ~ show
    ? List all containers, including stopped ones
    $ docker ps -a
    ~ every
    ? Run a program in a new container and get a shell in it
    $ docker run -it --rm {{image}} {{sh}}
    ~ interactive terminal start
    ? Run a container in the background and publish a port
    $ docker run -d -p {{8080}}:{{80}} --name {{name}} {{image}}
    ~ detached expose port map
    ? Run a container with the current folder mounted
    $ docker run --rm -v "$(pwd)":/app -w /app {{image}} {{command}}
    ~ volume bind mount share
    ? Open a shell in a running container
    $ docker exec -it {{container}} {{sh}}
    ~ enter attach login
    ? Follow a container's logs
    $ docker logs -f {{container}}
    ~ output tail watch
    ? Stop a container
    $ docker stop {{container}}
    ~ kill halt
    ? Delete a container
    $ docker rm {{container}}
    ~ remove
    ? Stop every running container
    $ docker stop $(docker ps -q)
    ~ all halt
    ? Delete every stopped container
    $ docker container prune
    ~ remove cleanup
    ? Copy a file out of a container
    $ docker cp {{container}}:{{path}} {{local_path}}
    ~ download extract

    sec Images
    ? List images
    $ docker images
    ~ show
    ? Build an image from the Dockerfile in this folder
    $ docker build -t {{name}} .
    ~ create tag
    ? Download an image
    $ docker pull {{image}}
    ~ fetch
    ? Delete an image
    $ docker rmi {{image}}
    ~ remove
    ? Delete images nothing uses
    $ docker image prune
    ~ cleanup unused dangling

    sec Compose and cleanup
    ? Start the services in docker-compose.yml
    $ docker compose up -d
    ~ run background
    ? Stop and remove the services
    $ docker compose down
    ~ shut
    ? Follow the services' logs
    $ docker compose logs -f
    ~ output
    ? Show how much disk space Docker uses
    $ docker system df
    ~ storage size
    ? Free disk space by deleting what is unused
    $ docker system prune
    ~ cleanup remove

    # --- chmod ---------------------------------------------------------------
    prog chmod | Change who can read, write and run a file
    use chmod [options] mode file ...
    tags permissions access mode executable
    ? Change a file's permissions
    $ chmod {{mode}} {{file}}
    ~ set access rights modify
    ? Make a file runnable
    $ chmod +x {{file}}
    ~ executable script permission
    ? Let the owner read and write, and everyone else only read
    $ chmod 644 {{file}}
    ~ permissions default
    ? Let the owner do anything and everyone else read and run
    $ chmod 755 {{file}}
    ~ permissions folder script
    ? Make a file private to its owner
    $ chmod 600 {{file}}
    ~ ssh key secret
    ? Change a folder and everything in it
    $ chmod -R {{755}} {{folder}}
    ~ recursive
    ? Take away all access from the group and others
    $ chmod go-rwx {{file}}
    ~ private remove
    ? Let the owner write
    $ chmod u+w {{file}}
    ~ add writable
    ? Let everyone read
    $ chmod a+r {{file}}
    ~ readable all

    # --- chown ---------------------------------------------------------------
    prog chown | Change who owns a file
    use chown [options] owner[:group] file ...
    tags owner group permissions
    ? Give a file to a user
    $ chown {{user}} {{file}}
    ~ owner change
    ? Give a file to a user and a group
    $ chown {{user}}:{{group}} {{file}}
    ? Change a folder and everything in it
    $ chown -R {{user}} {{folder}}
    ~ recursive
    ? Take ownership of a folder as yourself
    $ sudo chown -R "$(whoami)" {{folder}}
    ~ fix permissions denied me
    ? Change only the group
    $ chown :{{group}} {{file}}

    # --- xargs ---------------------------------------------------------------
    prog xargs | Build commands from what another command prints
    use xargs [options] [command [argument ...]]
    tags pipe arguments batch
    ? Run a command on each line of input
    $ {{command}} | xargs {{other_command}}
    ~ pipe arguments
    ? Run a command once per item
    $ {{command}} | xargs -n 1 {{other_command}}
    ~ one at a time each
    ? Put each item where you say
    $ {{command}} | xargs -I {} {{other_command}} {}
    ~ replace placeholder substitute
    ? Handle names with spaces safely, with find
    $ find {{folder}} -name "{{*.tmp}}" -print0 | xargs -0 rm
    ~ whitespace null delete
    ? Run several at once
    $ {{command}} | xargs -P {{4}} -n 1 {{other_command}}
    ~ parallel faster
    ? Ask before each run
    $ {{command}} | xargs -p {{other_command}}
    ~ prompt confirm
    ? Show each command before running it
    $ {{command}} | xargs -t {{other_command}}
    ~ verbose echo debug

    # --- awk -----------------------------------------------------------------
    prog awk | Pick apart and total up columns of text
    use awk [-F separator] 'program' [file ...]
    tags columns fields text report
    ? Print the first column
    $ awk '{print $1}' {{file}}
    ~ field extract cut
    ? Print the last column
    $ awk '{print $NF}' {{file}}
    ~ field extract
    ? Print columns separated by a comma
    $ awk -F, '{print $2}' {{file.csv}}
    ~ csv delimiter field separator
    ? Print only the lines that match
    $ awk '/{{pattern}}/' {{file}}
    ~ filter grep
    ? Print one line of a file
    $ awk 'NR=={{5}}' {{file}}
    ~ line number specific
    ? Add up a column
    $ awk '{sum += $1} END {print sum}' {{file}}
    ~ total sum
    ? Skip the first line
    $ awk 'NR > 1' {{file}}
    ~ header
    ? Remove repeated lines, keeping the order
    $ awk '!seen[$0]++' {{file}}
    ~ unique duplicates dedupe
    ? Count the columns on each line
    $ awk '{print NF}' {{file}}
    ~ fields number
    ? Print lines longer than 80 characters
    $ awk 'length > 80' {{file}}
    ~ wide

    # --- ps ------------------------------------------------------------------
    prog ps | List the processes that are running
    use ps [options]
    tags process running cpu memory
    ? List every process
    $ ps aux
    ~ all running show
    ? Find a process by name
    $ ps aux | grep "{{name}}"
    ~ search pid
    ? Find a process id by name
    $ pgrep -fl {{name}}
    ~ pid search
    ? Show the processes using the most CPU
    $ ps aux -r | head -n 10
    ~ busy slow cpu hog top
    ? Show the processes using the most memory
    $ ps aux -m | head -n 10
    ~ ram hog top
    ? Show one process
    $ ps -p {{pid}}
    ~ single pid
    ? Show how long each process has been running
    $ ps -axo pid,etime,command
    ~ uptime elapsed age
    ? Show a process and what started it
    $ ps -o pid,ppid,command -p {{pid}}
    ~ parent

    # --- kill ----------------------------------------------------------------
    prog kill | Stop processes
    use kill [-signal] pid ...
    use killall [-signal] name ...
    tags killall pkill stop terminate process signal
    ? Ask a process to quit
    $ kill {{pid}}
    ~ stop terminate end
    ? Force a process to quit
    $ kill -9 {{pid}}
    ~ stop frozen hung stuck sigkill
    ? Quit every process with a name
    $ killall {{name}}
    ~ stop all
    ? Force every process with a name to quit
    $ killall -9 {{name}}
    ~ frozen hung stuck
    ? Quit processes whose command line contains some text
    $ pkill -f "{{text}}"
    ~ match pattern
    ? Stop whatever is using a port
    $ lsof -ti :{{port}} | xargs kill
    ~ listening address already in use free
    ? Force whatever is using a port to stop
    $ lsof -ti :{{port}} | xargs kill -9
    ~ listening address already in use free
    ? Make a process reload its settings
    $ kill -HUP {{pid}}
    ~ reload restart config
    ? Restart the Dock
    $ killall Dock
    ~ frozen macos
    ? Restart Finder
    $ killall Finder
    ~ frozen macos
    ? Pause a process, then let it carry on
    $ kill -STOP {{pid}} && kill -CONT {{pid}}
    ~ suspend resume

    # --- lsof ----------------------------------------------------------------
    prog lsof | List open files and the ports programs use
    use lsof [options] [file ...]
    tags ports network listening files
    ? Show what is using a port
    $ lsof -i :{{port}}
    ~ listening who
    ? List every program listening on a port
    $ lsof -nP -iTCP -sTCP:LISTEN
    ~ servers open ports network
    ? Print only the id of what is using a port
    $ lsof -ti :{{port}}
    ~ pid
    ? Show the files and connections a process has open
    $ lsof -p {{pid}}
    ~ handles sockets
    ? Show which process has a file open
    $ lsof {{file}}
    ~ locked busy in use
    ? Show everything open under a folder
    $ lsof +D {{folder}}
    ~ busy unmount
    ? Show everything a user has open
    $ lsof -u {{user}}
    ? Show the network connections
    $ lsof -i -P -n
    ~ sockets established

    # --- rsync ---------------------------------------------------------------
    prog rsync | Copy files, sending only what has changed
    use rsync [options] source ... target
    tags sync backup copy mirror remote
    ? Copy a folder, keeping dates and permissions
    $ rsync -av {{source}}/ {{target}}/
    ~ sync backup archive
    ? Upload a folder to a server
    $ rsync -avz {{folder}} {{user}}@{{host}}:{{remote_path}}
    ~ send copy remote
    ? Download a folder from a server
    $ rsync -avz {{user}}@{{host}}:{{remote_path}} {{local_path}}
    ~ get copy remote
    ? Make the target match the source, deleting extras
    $ rsync -av --delete {{source}}/ {{target}}/
    ~ mirror sync exact
    ? Show what would be copied, without copying
    $ rsync -avn {{source}}/ {{target}}/
    ~ dry run preview
    ? Show progress, and keep partly copied files
    $ rsync -avP {{source}} {{target}}
    ~ resume progress large
    ? Leave some files out
    $ rsync -av --exclude="{{pattern}}" {{source}}/ {{target}}/
    ~ ignore skip
    ? Copy over ssh on another port
    $ rsync -av -e "ssh -p {{port}}" {{source}} {{user}}@{{host}}:{{remote_path}}
    ~ remote port

    # --- tmux ----------------------------------------------------------------
    prog tmux | Keep terminal sessions alive and split the screen
    use tmux [command [flags]]
    tags terminal multiplexer session screen
    ? Start a named session
    $ tmux new -s {{name}}
    ~ create new
    ? List the sessions
    $ tmux ls
    ~ show running
    ? Attach to a session
    $ tmux attach -t {{name}}
    ~ reconnect resume
    ? Attach to a session, or start it if there is none
    $ tmux new -As {{name}}
    ~ create reconnect
    ? Close a session
    $ tmux kill-session -t {{name}}
    ~ end delete
    ? Rename a session
    $ tmux rename-session -t {{old}} {{new}}
    ? Split the window side by side
    $ tmux split-window -h
    ~ pane vertical
    ? Split the window one above the other
    $ tmux split-window -v
    ~ pane horizontal
    ? Reload the tmux settings
    $ tmux source-file ~/.tmux.conf
    ~ config refresh
    ? Close every session
    $ tmux kill-server
    ~ everything stop

    # --- ping ----------------------------------------------------------------
    prog ping | Check that a machine answers
    use ping [options] host
    tags network connectivity latency
    ? Check that a host is reachable
    $ ping {{host}}
    ~ up online connection
    ? Send four pings and stop
    $ ping -c 4 {{host}}
    ~ count limited
    ? Send a ping every two seconds
    $ ping -i 2 {{host}}
    ~ interval
    ? Send one ping, and give up after a few seconds
    $ ping -c 1 -t 3 {{host}}
    ~ timeout single
    ? Print only the summary
    $ ping -c 4 -q {{host}}
    ~ quiet average latency

    # --- pbcopy --------------------------------------------------------------
    prog pbcopy | Use the clipboard from the terminal
    use pbcopy < file
    use pbpaste
    tags clipboard copy paste pbpaste macos
    ? Copy a file's contents to the clipboard
    $ pbcopy < {{file}}
    ~ yank
    ? Copy a command's output to the clipboard
    $ {{command}} | pbcopy
    ~ pipe
    ? Copy the current folder's path
    $ pwd | pbcopy
    ~ directory location
    ? Copy some text
    $ printf %s "{{text}}" | pbcopy
    ~ string
    ? Print what is on the clipboard
    $ pbpaste
    ~ paste show
    ? Save the clipboard to a file
    $ pbpaste > {{file}}
    ~ paste write
    ? Run a command on the clipboard's text
    $ pbpaste | {{command}}
    ~ pipe paste
    ? Sort the lines on the clipboard
    $ pbpaste | sort | pbcopy
    ~ transform clean

    # --- caffeinate ----------------------------------------------------------
    prog caffeinate | Keep the Mac awake
    use caffeinate [options] [command]
    tags sleep awake macos
    ? Keep the Mac awake until you press Ctrl-C
    $ caffeinate
    ~ prevent sleep stay on
    ? Keep it awake for a while, in seconds
    $ caffeinate -t {{3600}}
    ~ hour timer
    ? Keep it awake while a command runs
    $ caffeinate -i {{command}}
    ~ long running job
    ? Keep it awake until a process ends
    $ caffeinate -w {{pid}}
    ~ wait
    ? Keep the screen from sleeping
    $ caffeinate -d
    ~ display
    ? Wake the screen up
    $ caffeinate -u -t 2
    ~ display on

    # --- mdfind --------------------------------------------------------------
    prog mdfind | Search with Spotlight
    use mdfind [options] query
    tags spotlight search macos index
    ? Search for text anywhere
    $ mdfind "{{text}}"
    ~ spotlight find
    ? Search by file name
    $ mdfind -name "{{name}}"
    ~ filename locate
    ? Search only inside one folder
    $ mdfind -onlyin {{folder}} "{{text}}"
    ~ directory limit
    ? Find files bigger than 100 MB
    $ mdfind "kMDItemFSSize > 104857600"
    ~ large big huge size
    ? Find all PDFs
    $ mdfind "kMDItemContentType == 'com.adobe.pdf'"
    ~ kind type documents
    ? Count the matches
    $ mdfind -count "{{text}}"
    ~ how many
    ? Find an app by name
    $ mdfind "kMDItemKind == 'Application' && kMDItemDisplayName == '*{{name}}*'"
    ~ applications installed

    # --- diskutil ------------------------------------------------------------
    prog diskutil | Manage disks and volumes on a Mac
    use diskutil <verb> [options]
    tags disk volume usb eject macos
    ? List the disks and their volumes
    $ diskutil list
    ~ drives partitions show
    ? Show details about a disk or volume
    $ diskutil info {{disk}}
    ~ information
    ? Unmount a volume
    $ diskutil unmount {{volume}}
    ~ eject
    ? Unmount every volume on a disk
    $ diskutil unmountDisk {{disk}}
    ~ eject usb
    ? Eject a disk
    $ diskutil eject {{disk}}
    ~ usb safely remove
    ? Mount a volume
    $ diskutil mount {{disk}}
    ~ connect
    ? Check a volume for errors
    $ diskutil verifyVolume {{volume}}
    ~ repair health
    ? Show the APFS containers and volumes
    $ diskutil apfs list
    ~ space snapshot

    # --- tr ------------------------------------------------------------------
    prog tr | Swap or delete characters in a stream of text
    use tr [options] set1 [set2]
    tags text characters case translate pipe
    sec Change characters
    ? Make text upper case
    $ tr '[:lower:]' '[:upper:]' < {{file}}
    ~ capitals uppercase
    ? Make text lower case
    $ tr '[:upper:]' '[:lower:]' < {{file}}
    ~ lowercase
    ? Swap one character for another
    $ tr '{{a}}' '{{b}}' < {{file}}
    ~ replace substitute
    ? Turn tabs into commas
    $ tr '\t' ',' < {{file}}
    ~ csv separator
    ? Put each word on its own line
    $ tr -cs '[:alpha:]' '\n' < {{file}}
    ~ split words
    ? Change the text that is piped in
    $ echo "{{text}}" | tr '[:lower:]' '[:upper:]'
    ~ shout
    sec Delete and squeeze
    ? Delete some characters
    $ tr -d '{{chars}}' < {{file}}
    ~ remove strip
    ? Delete the carriage returns from a Windows file
    $ tr -d '\r' < {{file}}
    ~ crlf dos line endings
    ? Delete all the digits
    $ tr -d '[:digit:]' < {{file}}
    ~ numbers remove
    ? Keep only the printable characters
    $ tr -cd '[:print:]' < {{file}}
    ~ clean non-printing
    ? Squeeze runs of spaces into one
    $ tr -s ' ' < {{file}}
    ~ collapse repeated
    ? Make a random password
    $ LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c {{20}}
    ~ generate random string

    # --- which ---------------------------------------------------------------
    prog which | Find which program a command would run
    use which [-as] program ...
    tags path command locate executable
    ? Find the program a command runs
    $ which {{command}}
    ~ where location
    ? List every copy found on the PATH
    $ which -a {{command}}
    ~ all duplicates shadowed
    ? Look up several commands at once
    $ which {{command}} {{other}}
    ? Check quietly that a command is installed
    $ which -s {{command}} && echo found
    ~ exists available silent
    ? Warn in a script when a command is missing
    $ which -s {{command}} || echo "{{command}} is missing"
    ~ dependency test
    ? Look in a different list of folders
    $ PATH={{/usr/bin:/bin}} which {{command}}
    ~ search path
    ? See the details of the program a command runs
    $ ls -l "$(which {{command}})"
    ~ link version
    ? Read a script that is on the PATH
    $ cat "$(which {{script}})"
    ~ view source
    ? Find out whether a name is an alias or a function
    $ type -a {{command}}
    ~ builtin shell

    # --- touch ---------------------------------------------------------------
    prog touch | Create files and set their dates
    use touch [options] file ...
    tags file timestamp create modified date empty
    sec Create
    ? Create an empty file
    $ touch {{file}}
    ~ new make blank
    ? Create several files at once
    $ touch {{file1}} {{file2}} {{file3}}
    ~ many
    ? Create a numbered set of files
    $ touch file{1..5}.txt
    ~ sequence range
    ? Set the time to now, but never create the file
    $ touch -c {{file}}
    ~ update existing
    sec Set the times
    ? Set the modified time from a date
    $ touch -d "{{2024-01-31T15:30:00}}" {{file}}
    ~ change specific
    ? Set the time as digits, year first
    $ touch -t {{202401311530}} {{file}}
    ~ yyyymmddhhmm
    ? Give a file the time of another file
    $ touch -r {{reference}} {{file}}
    ~ copy same match
    ? Change only the modified time
    $ touch -m {{file}}
    ? Change only the access time
    $ touch -a {{file}}
    ~ atime
    ? Move a file's time back by one hour
    $ touch -A -010000 {{file}}
    ~ adjust shift earlier
    ? Set the time of a shortcut itself, not of what it points to
    $ touch -h {{file}}
    ~ alias

    # --- basename ------------------------------------------------------------
    prog basename | Print the last part of a path
    use basename string [suffix]
    use basename [-a] [-s suffix] string ...
    tags path file name filename strip extension
    ? Print the file name from a path
    $ basename {{path}}
    ~ strip folders
    ? Drop the extension too
    $ basename {{path}} {{.txt}}
    ~ suffix remove
    ? Drop the extension with -s
    $ basename -s {{.txt}} {{path}}
    ~ suffix
    ? Do several paths at once
    $ basename -a {{path1}} {{path2}}
    ~ many list
    ? Do several paths and drop the extension from each
    $ basename -a -s {{.txt}} {{path1}} {{path2}}
    ? Print the name of the current folder
    $ basename "$PWD"
    ~ where am i
    ? Keep the name of a file in a variable
    $ name=$(basename {{path}})
    ~ script
    ? Print the names of all the files found
    $ find {{folder}} -type f -print0 | xargs -0 basename -a
    ~ strip folders list

    # --- dirname -------------------------------------------------------------
    prog dirname | Print a path without its last part
    use dirname string ...
    tags path folder directory parent
    ? Print the folder a file is in
    $ dirname {{path}}
    ~ parent
    ? Do several paths at once
    $ dirname {{path1}} {{path2}}
    ~ many list
    ? Go up two folders
    $ dirname "$(dirname {{path}})"
    ~ grandparent
    ? Print the parent of the current folder
    $ dirname "$PWD"
    ~ up
    ? Change to the folder a script lives in
    $ cd "$(dirname "$0")"
    ~ script location
    ? Find the folder a program is installed in
    $ dirname "$(which {{command}})"
    ~ where
    ? Make the folder a new file will go in
    $ mkdir -p "$(dirname {{path}})"
    ~ parents create
    ? List the folders that hold matching files
    $ find {{folder}} -name '{{*.log}}' | xargs -n 1 dirname | sort -u
    ~ unique

    # --- dscacheutil ---------------------------------------------------------
    prog dscacheutil | Look things up in, and clear, the macOS directory cache
    use dscacheutil -q category [-a key value]
    use dscacheutil -cachedump [-buckets] [-entries [category]]
    use dscacheutil -configuration | -statistics | -flushcache
    tags dns cache flush network host lookup user group macos
    sec Clear the cache
    ? Flush the DNS cache
    $ sudo dscacheutil -flushcache
    ~ reset clear refresh
    ? Flush the DNS cache and restart the resolver
    $ sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder
    ~ dns not updating
    sec Look things up
    ? Look up a host the way apps do
    $ dscacheutil -q host -a name {{hostname}}
    ~ resolve address
    ? Look up the names of an address
    $ dscacheutil -q host -a ip_address {{address}}
    ~ reverse
    ? List every user
    $ dscacheutil -q user
    ~ accounts
    ? Look up one user
    $ dscacheutil -q user -a name {{username}}
    ~ account home shell
    ? Look up a user by number
    $ dscacheutil -q user -a uid {{501}}
    ~ id
    ? Look up the service that uses a port
    $ dscacheutil -q service -a port {{443}}
    ~ protocol
    sec Inspect the cache
    ? Show how the cache is set up
    $ dscacheutil -configuration
    ~ search policy settings
    ? Show how well the cache is working
    $ dscacheutil -statistics
    ~ hits misses
    ? Show an overview of what is cached
    $ dscacheutil -cachedump
    ? Show every cached host
    $ dscacheutil -cachedump -entries host
    ~ admin entries

    # --- log -----------------------------------------------------------------
    # zsh has its own `log` builtin, so these go through `command` to reach /usr/bin/log.
    prog log | Read the macOS system log
    use log <command> [options]
    tags logs console unified debug oslog errors macos
    sec Look back
    ? Show the last hour of messages
    $ command log show --last 1h
    ~ recent history
    ? Show everything since the last boot
    $ command log show --last boot
    ~ restart startup
    ? Show messages between two times
    $ command log show --start "{{2024-01-31 09:00:00}}" --end "{{2024-01-31 10:00:00}}"
    ~ window range
    sec Filter
    ? Show the messages of one process
    $ command log show --last 1h --predicate 'process == "{{Finder}}"'
    ~ app
    ? Show a process's errors and faults, in shorthand
    $ command log show --last 1h --predicate 'p={{Finder}} and type=error|fault'
    ~ problems crash
    ? Show the messages of one subsystem
    $ command log show --last 1h --predicate 'subsystem == "{{com.apple.example}}"'
    ~ framework
    ? Show messages that contain some text
    $ command log show --last 1h --predicate 'eventMessage contains "{{text}}"'
    ~ search grep
    sec Watch and save
    ? Watch messages as they arrive
    $ command log stream
    ~ live follow tail
    ? Watch one process, including debug messages
    $ command log stream --level debug --process {{Finder}}
    ~ live
    ? Save the logs to an archive
    $ sudo log collect --last 1h --output {{folder}}
    ~ share support diagnose
    ? Read a saved archive
    $ command log show --archive {{file.logarchive}}
    ~ open

    # --- env -----------------------------------------------------------------
    prog env | Show or change the environment a command runs in
    use env [options] [name=value ...] [command [argument ...]]
    tags environment variables path run shell
    ? Print every environment variable
    $ env
    ~ show list
    ? Print the variables in order
    $ env | sort
    ? Find a variable
    $ env | grep -i {{name}}
    ~ search
    ? Run a command with a variable set
    $ env {{NAME}}={{value}} {{command}}
    ~ temporary
    ? Run a command with an empty environment
    $ env -i {{command}}
    ~ clean reproducible
    ? Run a command with only HOME and PATH set
    $ env -i HOME="$HOME" PATH="$PATH" {{command}}
    ~ minimal
    ? Run a command without a variable
    $ env -u {{NAME}} {{command}}
    ~ unset remove
    ? Run a command in another folder
    $ env -C {{folder}} {{command}}
    ~ directory cd
    ? Look for the command in other folders
    $ env -P {{/usr/bin:/bin}} {{command}}
    ~ path search
    ? Show each step env takes
    $ env -v {{NAME}}={{value}} {{command}}
    ~ verbose debug
    ? Print the variables separated by NUL, one per line
    $ env -0 | tr '\0' '\n'
    ~ newline
    ? Split one string into several arguments
    $ env -S '{{NAME}}=${HOME}/{{folder}} {{command}}'
    ~ shebang substitute

    # --- date ----------------------------------------------------------------
    prog date | Show or set the date and time
    use date [options] [+format]
    use date -v [+|-]val[y|m|w|d|H|M|S] [+format]
    tags time clock timestamp format epoch timezone utc
    sec Show it
    ? Show the date and time
    $ date
    ~ now today
    ? Show it in UTC
    $ date -u
    ~ gmt zulu
    ? Show it in ISO 8601 format
    $ date -Iseconds
    ~ iso timestamp
    ? Show the date the way you say
    $ date "+{{%Y-%m-%d}}"
    ~ format strftime
    ? Make a timestamp for a file name
    $ date +%Y%m%d-%H%M%S
    ~ backup name
    ? Show seconds since 1970
    $ date +%s
    ~ epoch unix
    ? Show the time in another time zone
    $ TZ={{America/Los_Angeles}} date
    ~ zone convert
    sec Convert and calculate
    ? Turn seconds since 1970 into a date
    $ date -r {{1700000000}}
    ~ epoch unix
    ? Show tomorrow's date
    $ date -v+1d
    ~ next day
    ? Show the date a week ago
    $ date -v-7d +%Y-%m-%d
    ~ last week ago
    ? Show the last day of this month
    $ date -v1d -v+1m -v-1d
    ~ end of month
    ? Read a date in one format and print it in another
    $ date -j -f "%Y-%m-%d" "{{2024-01-31}}" "+%s"
    ~ parse convert

    # --- less ----------------------------------------------------------------
    prog less | Page through a file or a command's output
    use less [options] [file ...]
    tags pager scroll view read search output log
    sec Open
    ? Page through a file
    $ less {{file}}
    ~ view read
    ? Page through the output of a command
    $ {{command}} | less
    ~ pipe
    ? Page through coloured output
    $ {{command}} | less -R
    ~ colors ansi
    ? Open several files, then move between them
    $ less {{file1}} {{file2}}
    ~ next
    ? Open a file at the first match of a pattern
    $ less -p "{{pattern}}" {{file}}
    ~ search jump
    ? Open a file at a line number
    $ less +{{100}}g {{file}}
    ~ goto
    ? Follow a file as it grows
    $ less +F {{file}}
    ~ tail live log
    sec Change how it looks
    ? Show line numbers
    $ less -N {{file}}
    ? Cut long lines instead of wrapping them
    $ less -S {{file}}
    ~ wide horizontal scroll
    ? Ignore case when searching
    $ less -i {{file}}
    ~ insensitive
    ? Squeeze blank lines into one
    $ less -s {{file}}
    ~ empty
    ? Print short files, and page only long ones
    $ less -FRX {{file}}
    ~ cat quit one screen

    # --- stat ----------------------------------------------------------------
    prog stat | Show details about a file
    use stat [options] [file ...]
    tags file size mode modified inode owner
    ? Show everything about a file
    $ stat {{file}}
    ~ details info
    ? Show it in a longer, readable layout
    $ stat -x {{file}}
    ~ verbose linux
    ? Show it the way ls -l does
    $ stat -l {{file}}
    ~ long listing
    ? Print only the size in bytes
    $ stat -f %z {{file}}
    ~ length
    ? Print the mode as a number
    $ stat -f %Lp {{file}}
    ~ mode chmod octal
    ? Print the mode as letters
    $ stat -f %Sp {{file}}
    ~ rwx
    ? Print the owner
    $ stat -f %Su {{file}}
    ~ user
    ? Print the modified time
    $ stat -f %Sm {{file}}
    ~ mtime date
    ? Print the modified time in your own format
    $ stat -f %Sm -t "%Y-%m-%d %H:%M:%S" {{file}}
    ~ strftime
    ? Print the modified time as seconds since 1970
    $ stat -f %m {{file}}
    ~ epoch
    ? Print where a symbolic link points
    $ stat -f %Y {{link}}
    ~ symlink target
    ? Print each file's size and name
    $ stat -f "%z %N" {{folder}}/*
    ~ list

    # --- tee -----------------------------------------------------------------
    prog tee | Save output to a file and still see it
    use tee [-ai] [file ...]
    tags pipe output save log stdout redirect
    ? Show the output and save it to a file
    $ {{command}} | tee {{file}}
    ~ copy duplicate
    ? Add to the file instead of replacing it
    $ {{command}} | tee -a {{file}}
    ~ append
    ? Save the output to several files
    $ {{command}} | tee {{file1}} {{file2}}
    ? Save the errors too
    $ {{command}} 2>&1 | tee {{file}}
    ~ stderr log
    ? Save a copy in the middle of a pipeline
    $ {{command}} | tee {{file}} | wc -l
    ~ branch
    ? Write a file that needs admin rights
    $ echo "{{text}}" | sudo tee {{file}} > /dev/null
    ~ root sudo redirect
    ? Add a line to a file that needs admin rights
    $ echo "{{text}}" | sudo tee -a {{file}} > /dev/null
    ~ root sudo append
    ? Keep saving when you press Ctrl-C
    $ {{command}} | tee -i {{file}}
    ~ interrupt
    ? Show the output and put it on the clipboard
    $ {{command}} | tee /dev/tty | pbcopy
    ~ copy paste

    # --- ipconfig ------------------------------------------------------------
    prog ipconfig | See and renew a Mac's IP configuration
    use ipconfig <verb> [interface]
    tags network ip address dhcp wifi interface macos
    ? List the network interfaces
    $ ipconfig getiflist
    ~ devices en0
    ? Print the IP address of Wi-Fi
    $ ipconfig getifaddr en0
    ~ my ip local address
    ? Print the IP address of another interface
    $ ipconfig getifaddr {{interface}}
    ~ ethernet
    ? Show the whole IP configuration of an interface
    $ ipconfig getsummary {{interface}}
    ~ dhcp router dns lease
    ? Print the router an interface was given
    $ ipconfig getoption {{interface}} router
    ~ gateway
    ? Print the DNS servers an interface was given
    $ ipconfig getoption {{interface}} domain_name_server
    ~ nameserver
    ? Show the DHCP packet an interface received
    $ ipconfig getpacket {{interface}}
    ~ lease
    ? Show the IPv6 router advertisement
    $ ipconfig getra {{interface}}
    ~ ipv6 prefix
    ? Renew the DHCP lease
    $ sudo ipconfig set {{interface}} DHCP
    ~ refresh new address
    ? Wait until every network service is configured
    $ ipconfig waitall
    ~ boot script ready

    # --- ifconfig ------------------------------------------------------------
    prog ifconfig | Show and change network interfaces
    use ifconfig [options] [interface]
    tags network ip address mac interface wifi macos
    ? Show every active interface
    $ ifconfig
    ~ addresses
    ? Show every interface, including the ones that are down
    $ ifconfig -a
    ~ all
    ? List only the interface names
    $ ifconfig -l
    ~ devices
    ? List only the interfaces that are up
    $ ifconfig -lu
    ~ active
    ? Show one interface
    $ ifconfig {{interface}}
    ~ en0
    ? Show the IPv4 address of an interface
    $ ifconfig {{interface}} | grep 'inet '
    ~ my ip
    ? Show the MAC address of an interface
    $ ifconfig {{interface}} | grep ether
    ~ hardware
    ? Show how long each address is valid
    $ ifconfig -L {{interface}}
    ~ lease lifetime
    ? Show the media an interface supports
    $ ifconfig -m {{interface}}
    ~ speed ethernet
    ? Turn an interface off
    $ sudo ifconfig {{interface}} down
    ~ disable
    ? Turn an interface on
    $ sudo ifconfig {{interface}} up
    ~ enable

    # --- networksetup --------------------------------------------------------
    prog networksetup | Change network settings from the terminal
    use networksetup -<command> [arguments]
    tags network wifi dns proxy service hostname macos
    sec Look
    ? List the network services
    $ networksetup -listallnetworkservices
    ~ interfaces wifi ethernet
    ? List the hardware ports and their devices
    $ networksetup -listallhardwareports
    ~ en0 mac address
    ? Show the IP details of a service
    $ networksetup -getinfo "{{service}}"
    ~ router subnet address
    ? Show the DNS servers of a service
    $ networksetup -getdnsservers "{{service}}"
    ~ nameserver
    ? Show the Wi-Fi network you are on
    $ networksetup -getairportnetwork {{device}}
    ~ ssid
    ? List the Wi-Fi networks this Mac remembers
    $ networksetup -listpreferredwirelessnetworks {{device}}
    ~ saved known
    sec Change
    ? Set the DNS servers of a service
    $ sudo networksetup -setdnsservers "{{service}}" {{1.1.1.1}} {{1.0.0.1}}
    ~ nameserver cloudflare
    ? Go back to the DNS servers the network gives
    $ sudo networksetup -setdnsservers "{{service}}" Empty
    ~ reset clear
    ? Use DHCP on a service
    $ sudo networksetup -setdhcp "{{service}}"
    ~ automatic
    ? Turn Wi-Fi off
    $ networksetup -setairportpower {{device}} off
    ~ disable radio
    ? Turn Wi-Fi on
    $ networksetup -setairportpower {{device}} on
    ~ enable radio
    ? Set the computer name
    $ sudo networksetup -setcomputername "{{name}}"
    ~ rename

    # --- scutil --------------------------------------------------------------
    prog scutil | Read and set the Mac's names and network configuration
    use scutil [options]
    tags network dns hostname proxy vpn reachability macos
    ? Show the computer name
    $ scutil --get ComputerName
    ~ hostname
    ? Show the local host name used by Bonjour
    $ scutil --get LocalHostName
    ~ bonjour .local
    ? Set the local host name
    $ sudo scutil --set LocalHostName {{name}}
    ~ rename
    ? Show the DNS configuration
    $ scutil --dns
    ~ resolvers nameserver search domain
    ? Show only the DNS servers in use
    $ scutil --dns | grep nameserver
    ~ resolver
    ? Show the proxy configuration
    $ scutil --proxy
    ~ http https
    ? List the VPN connections
    $ scutil --nc list
    ~ network connection
    ? Check whether a host is reachable
    $ scutil -r {{host}}
    ~ online internet
    ? Keep watching whether a host is reachable
    $ scutil -W -r {{host}}
    ~ changes monitor
    ? Renew the DHCP lease of an interface
    $ sudo scutil --renew {{interface}}
    ~ refresh
    ? Wait for a network key to appear
    $ scutil -w {{State:/Network/Global/IPv4}} -t {{30}}
    ~ script boot

    # --- route ---------------------------------------------------------------
    prog route | Show and change the routing table
    use route [options] <command> [destination] [gateway]
    tags network gateway routing vpn ip macos
    ? Show the route to a destination
    $ route -n get {{host}}
    ~ which interface path
    ? Show the default route
    $ route -n get default
    ~ gateway router
    ? Show the route to an IPv6 destination
    $ route -n get -inet6 {{host}}
    ~ ipv6
    ? Add a route to a network
    $ sudo route -n add -net {{10.0.0.0/24}} {{gateway}}
    ~ static vpn
    ? Add a route to one host
    $ sudo route -n add -host {{host}} {{gateway}}
    ~ static
    ? Add a route out of an interface
    $ sudo route -n add -net {{10.0.0.0/24}} -interface {{interface}}
    ~ device
    ? Change the gateway of a route
    $ sudo route -n change -net {{10.0.0.0/24}} {{gateway}}
    ~ edit update
    ? Delete a route
    $ sudo route -n delete -net {{10.0.0.0/24}}
    ~ remove
    ? Delete every gateway route
    $ sudo route -n flush
    ~ reset clear cuts the network
    ? Watch routing changes as they happen
    $ route -n monitor
    ~ live events

    # --- arp -----------------------------------------------------------------
    prog arp | See the machines your Mac has talked to on the local network
    use arp [options] [host]
    tags network mac address lan neighbors ethernet macos
    ? Show the ARP table
    $ arp -a
    ~ neighbours devices
    ? Show it with addresses as numbers
    $ arp -an
    ~ fast no dns
    ? Show one host
    $ arp {{host}}
    ~ mac address of
    ? Show only one interface
    $ arp -a -i {{interface}}
    ~ en0
    ? Find a device by part of its MAC address
    $ arp -an | grep -i {{aa:bb}}
    ~ search vendor
    ? Show how reachable each neighbour is
    $ arp -a -l
    ~ link layer
    ? Delete an entry
    $ sudo arp -d {{host}}
    ~ remove stale
    ? Delete every entry
    $ sudo arp -d -a
    ~ flush clear
    ? Add a fixed entry
    $ sudo arp -s {{host}} {{aa:bb:cc:dd:ee:ff}}
    ~ static
    ? Add a fixed entry, replacing one that is there
    $ sudo arp -S {{host}} {{aa:bb:cc:dd:ee:ff}}
    ~ overwrite

    # --- netstat -------------------------------------------------------------
    prog netstat | Show network connections, routes and traffic
    use netstat [options]
    tags network ports sockets connections routing interfaces statistics macos
    ? Show the ports that are listening for TCP
    $ netstat -an -p tcp | grep LISTEN
    ~ open servers
    ? Show every connection and listener
    $ netstat -an
    ~ sockets numbers
    ? Find what is using a port
    $ netstat -an | grep {{8080}}
    ~ busy in use
    ? Show only IPv4
    $ netstat -an -f inet
    ~ family
    ? Show Unix sockets
    $ netstat -a -f unix
    ~ local ipc
    ? Show the routing table
    $ netstat -rn
    ~ gateway
    ? Show the interfaces and their traffic
    $ netstat -i
    ~ packets errors
    ? Show how many bytes each interface has moved
    $ netstat -ib
    ~ data usage
    ? Watch one interface every second
    $ netstat -w 1 -I {{interface}}
    ~ live bandwidth
    ? Show statistics for one protocol
    $ netstat -s -p {{tcp}}
    ~ retransmits errors
    ? Show how full the listen queues are
    $ netstat -L
    ~ backlog
    ? Show the memory buffer statistics
    $ netstat -m
    ~ mbuf

    # --- traceroute ----------------------------------------------------------
    prog traceroute | Show the path packets take to a machine
    use traceroute [options] host
    tags network path hops latency routing dns macos
    ? Trace the route to a host
    $ traceroute {{host}}
    ~ path hops
    ? Trace it without looking up names
    $ traceroute -n {{host}}
    ~ faster numbers
    ? Use ICMP echo requests, like ping
    $ traceroute -I {{host}}
    ~ blocked udp
    ? Probe a TCP port, to get through a firewall
    $ traceroute -P tcp -p {{443}} {{host}}
    ~ https firewall
    ? Stop after fewer hops
    $ traceroute -m {{15}} {{host}}
    ~ limit ttl
    ? Send only one probe per hop
    $ traceroute -q 1 {{host}}
    ~ quick
    ? Wait less for each reply
    $ traceroute -w {{2}} {{host}}
    ~ timeout
    ? Start at a later hop
    $ traceroute -f {{3}} {{host}}
    ~ skip first
    ? Show the AS number of each hop
    $ traceroute -a {{host}}
    ~ provider network owner
    ? Send the probes from one interface
    $ traceroute -i {{interface}} {{host}}
    ~ source vpn
    ? Count the unanswered probes for each hop
    $ traceroute -S {{host}}
    ~ packet loss

    # --- pmset ---------------------------------------------------------------
    prog pmset | Read and change the Mac's power and sleep settings
    use pmset [-a | -b | -c | -u] <setting> <value>
    use pmset -g [<what>]
    tags power sleep battery wake schedule energy macos
    sec Look
    ? Show the current power settings
    $ pmset -g
    ~ sleep display
    ? Show the battery state
    $ pmset -g batt
    ~ charge percent
    ? Show what is keeping the Mac awake
    $ pmset -g assertions
    ~ prevent sleep caffeinate
    ? Show the recent power log
    $ pmset -g log | tail -n {{30}}
    ~ wake reason sleep history
    ? Show the scheduled wake and sleep events
    $ pmset -g sched
    ~ timer
    sec Change
    ? Sleep right now
    $ pmset sleepnow
    ~ suspend
    ? Turn the display off right now
    $ pmset displaysleepnow
    ~ screen
    ? Sleep after some minutes when plugged in
    $ sudo pmset -c sleep {{30}}
    ~ idle charger
    ? Turn the display off after some minutes on battery
    $ sudo pmset -b displaysleep {{10}}
    ~ idle
    ? Wake the Mac at a set time
    $ sudo pmset schedule wake "{{12/31/2026 07:00:00}}"
    ~ alarm
    ? Wake the Mac every weekday morning
    $ sudo pmset repeat wake MTWRF {{07:00:00}}
    ~ repeat daily
    ? Cancel the repeating schedule
    $ sudo pmset repeat cancel
    ~ remove
    ? Put every power setting back to its default
    $ sudo pmset restoredefaults
    ~ reset

    # --- launchctl -----------------------------------------------------------
    prog launchctl | Start, stop and inspect background services
    use launchctl <command> [target]
    tags launchd services daemon agent plist startup macos
    ? List the jobs that are loaded
    $ launchctl list
    ~ running agents
    ? Find one job in the list
    $ launchctl list | grep {{name}}
    ~ search
    ? Show the state of a service
    $ launchctl print gui/$(id -u)/{{label}}
    ~ details status
    ? Load a user agent from a property list
    $ launchctl bootstrap gui/$(id -u) {{file.plist}}
    ~ start install
    ? Unload a user agent
    $ launchctl bootout gui/$(id -u) {{file.plist}}
    ~ stop uninstall
    ? Start a service now
    $ launchctl kickstart gui/$(id -u)/{{label}}
    ~ run
    ? Restart a service, killing it first
    $ launchctl kickstart -k gui/$(id -u)/{{label}}
    ~ relaunch
    ? Stop a service loading at login
    $ launchctl disable gui/$(id -u)/{{label}}
    ~ startup
    ? Let a service load again
    $ launchctl enable gui/$(id -u)/{{label}}
    ~ startup
    ? List the services that are disabled
    $ launchctl print-disabled gui/$(id -u)
    ~ off
    ? Say why a service was started
    $ launchctl blame gui/$(id -u)/{{label}}
    ~ reason
    ? Explain an error code
    $ launchctl error {{code}}
    ~ meaning

    # --- mdutil --------------------------------------------------------------
    prog mdutil | Manage the Spotlight index
    use mdutil [options] volume
    tags spotlight index search volume macos
    ? Show whether a volume is indexed
    $ mdutil -s {{/}}
    ~ status
    ? Show the status of every volume
    $ mdutil -a -s
    ~ all
    ? Turn indexing on for a volume
    $ sudo mdutil -i on {{/}}
    ~ enable
    ? Turn indexing off for a volume
    $ sudo mdutil -i off {{/}}
    ~ disable
    ? Rebuild the index when search is wrong
    $ sudo mdutil -E {{/}}
    ~ erase reindex broken
    ? Keep Spotlight out of an external drive
    $ sudo mdutil -i off /Volumes/{{name}}
    ~ usb
    ? Turn Spotlight searches off for a volume
    $ sudo mdutil -d {{volume}}
    ~ hide
    ? Show more detail about the index
    $ mdutil -s -v {{/}}
    ~ verbose

    # --- softwareupdate ------------------------------------------------------
    prog softwareupdate | Check for and install macOS updates
    use softwareupdate [options]
    tags update upgrade install macos rosetta security
    ? List the updates that are available
    $ softwareupdate -l
    ~ check
    ? Install every update
    $ sudo softwareupdate -ia
    ~ upgrade all
    ? Install only the recommended updates
    $ sudo softwareupdate -ir
    ~ safe
    ? Install one update by its label
    $ sudo softwareupdate -i "{{label}}"
    ~ single
    ? Install everything, then restart if needed
    $ sudo softwareupdate -iaR
    ~ reboot
    ? Download the updates without installing them
    $ sudo softwareupdate -d -a
    ~ fetch later
    ? Install only the macOS updates
    $ sudo softwareupdate -i -a --os-only
    ~ system
    ? Install only the Safari update
    $ sudo softwareupdate -i -a --safari-only
    ~ browser
    ? List the full macOS installers on offer
    $ softwareupdate --list-full-installers
    ~ versions download
    ? Install Rosetta, for apps built for Intel
    $ sudo softwareupdate --install-rosetta --agree-to-license
    ~ x86 translation

    # --- tmutil --------------------------------------------------------------
    prog tmutil | Control Time Machine from the terminal
    use tmutil <verb> [options]
    tags backup time machine snapshot restore exclude macos
    ? Start a backup
    $ tmutil startbackup
    ~ run now
    ? Start a backup and wait for it to finish
    $ tmutil startbackup --block
    ~ script
    ? Stop the backup that is running
    $ tmutil stopbackup
    ~ cancel
    ? Show where backups go
    $ tmutil destinationinfo
    ~ disk destination
    ? List the backups
    $ tmutil listbackups
    ~ history
    ? Print the path of the newest backup
    $ tmutil latestbackup
    ~ last
    ? Make a local snapshot now
    $ tmutil localsnapshot
    ~ restore point
    ? List the local snapshots of a volume
    $ tmutil listlocalsnapshots /
    ~ space
    ? Delete the local snapshot of a date
    $ tmutil deletelocalsnapshots {{2026-01-31-120000}}
    ~ remove free space
    ? Free space by thinning the local snapshots
    $ sudo tmutil thinlocalsnapshots / {{10000000000}} 4
    ~ purge disk full
    ? Leave a folder out of backups
    $ sudo tmutil addexclusion -p {{folder}}
    ~ skip node_modules
    ? Check whether a folder is left out
    $ tmutil isexcluded {{folder}}
    ~ skipped

    # --- hdiutil -------------------------------------------------------------
    prog hdiutil | Make, mount and convert disk images
    use hdiutil <verb> [options] [image]
    tags disk image dmg iso mount encrypt macos
    ? Mount a disk image
    $ hdiutil attach {{file.dmg}}
    ~ open install
    ? Mount it read-only
    $ hdiutil attach -readonly {{file.dmg}}
    ~ safe inspect
    ? Mount it at a place of your choice, out of Finder
    $ hdiutil attach -nobrowse -mountpoint {{folder}} {{file.dmg}}
    ~ hidden
    ? Unmount a disk image
    $ hdiutil detach {{/Volumes/name}}
    ~ eject
    ? Unmount it even if files are open
    $ hdiutil detach -force {{/Volumes/name}}
    ~ busy
    ? List the images that are mounted
    $ hdiutil info
    ~ attached
    ? Make an image from a folder
    $ hdiutil create -srcfolder {{folder}} -volname "{{name}}" {{file.dmg}}
    ~ package distribute
    ? Make an empty image
    $ hdiutil create -size {{100m}} -fs APFS -volname "{{name}}" {{file.dmg}}
    ~ blank new
    ? Make an encrypted image
    $ hdiutil create -encryption -size {{100m}} -fs APFS -volname "{{name}}" {{file.dmg}}
    ~ password secure
    ? Compress an image
    $ hdiutil convert {{in.dmg}} -format UDZO -o {{out.dmg}}
    ~ smaller shrink
    ? Check an image for errors
    $ hdiutil verify {{file.dmg}}
    ~ integrity
    ? Print the checksum of an image
    $ hdiutil checksum -type SHA256 {{file.dmg}}
    ~ hash

    # --- plutil --------------------------------------------------------------
    prog plutil | Read, check and edit property list files
    use plutil [options] file ...
    tags plist property list xml json preferences info macos
    ? Print a property list in a readable form
    $ plutil -p {{file.plist}}
    ~ show view
    ? Check a property list for errors
    $ plutil -lint {{file.plist}}
    ~ validate
    ? Print a property list as JSON
    $ plutil -convert json -r -o - {{file.plist}}
    ~ export
    ? Convert a file to XML, in place
    $ plutil -convert xml1 {{file.plist}}
    ~ readable text
    ? Convert a file to binary, in place
    $ plutil -convert binary1 {{file.plist}}
    ~ compact
    ? Print one value
    $ plutil -extract {{key}} raw -o - {{file.plist}}
    ~ read get
    ? Print the version of an app
    $ plutil -extract CFBundleShortVersionString raw -o - {{App.app}}/Contents/Info.plist
    ~ bundle info
    ? Print the type of a value
    $ plutil -type {{key}} {{file.plist}}
    ~ kind
    ? Add a value
    $ plutil -insert {{key}} -string "{{value}}" {{file.plist}}
    ~ set new
    ? Change a value
    $ plutil -replace {{key}} -string "{{value}}" {{file.plist}}
    ~ edit update
    ? Remove a value
    $ plutil -remove {{key}} {{file.plist}}
    ~ delete
    ? Make an empty property list
    $ plutil -create xml1 {{file.plist}}
    ~ new blank

    # --- xattr ---------------------------------------------------------------
    prog xattr | Read and change a file's extended attributes
    use xattr [options] file ...
    tags metadata quarantine gatekeeper attributes download macos
    ? List the attributes of a file
    $ xattr {{file}}
    ~ show names
    ? Show the names and the values
    $ xattr -l {{file}}
    ~ long
    ? Print one attribute
    $ xattr -p {{com.apple.quarantine}} {{file}}
    ~ read get
    ? Let a downloaded app open without the warning
    $ xattr -d com.apple.quarantine {{file}}
    ~ gatekeeper damaged unidentified developer
    ? Do that for an app and everything inside it
    $ xattr -dr com.apple.quarantine {{App.app}}
    ~ gatekeeper recursive
    ? Remove every attribute from a file
    $ xattr -c {{file}}
    ~ clear strip
    ? Remove every attribute from a folder and what is in it
    $ xattr -cr {{folder}}
    ~ clean recursive
    ? Set an attribute
    $ xattr -w {{name}} "{{value}}" {{file}}
    ~ write add
    ? List the attributes of everything in a folder
    $ xattr -r {{folder}}
    ~ recursive find
    ? Show the values in hexadecimal
    $ xattr -lx {{file}}
    ~ hex binary

    # --- say -----------------------------------------------------------------
    prog say | Speak text out loud
    use say [options] [text]
    tags speech voice audio text accessibility macos
    ? Speak some text
    $ say "{{text}}"
    ~ talk read aloud
    ? Speak with a chosen voice
    $ say -v {{Samantha}} "{{text}}"
    ~ accent
    ? List the voices
    $ say -v '?'
    ~ languages
    ? Speak faster or slower, in words per minute
    $ say -r {{200}} "{{text}}"
    ~ speed rate
    ? Read a file out loud
    $ say -f {{file}}
    ~ document
    ? Speak what another command prints
    $ {{command}} | say
    ~ pipe
    ? Save the speech to an audio file
    $ say -o {{file.aiff}} "{{text}}"
    ~ record export
    ? Save the speech as an M4A file
    $ say --file-format=m4af -o {{file.m4a}} "{{text}}"
    ~ aac mp4
    ? Say when a long command is finished
    $ {{command}}; say "{{done}}"
    ~ notify alert
    ? List the audio devices
    $ say -a '?'
    ~ output speakers
    ? Print the text and highlight each word as it is spoken
    $ say -i "{{text}}"
    ~ interactive

    # --- screencapture -------------------------------------------------------
    prog screencapture | Take screenshots from the terminal
    use screencapture [options] [file]
    tags screenshot screen capture image window clipboard macos
    ? Take a screenshot of the whole screen
    $ screencapture {{file.png}}
    ~ save
    ? Take it without the shutter sound
    $ screencapture -x {{file.png}}
    ~ silent quiet
    ? Pick an area with the mouse
    $ screencapture -i {{file.png}}
    ~ select region
    ? Pick a window with the mouse
    $ screencapture -iw {{file.png}}
    ~ click
    ? Pick a window, without its shadow
    $ screencapture -iwo {{file.png}}
    ~ clean
    ? Copy a picked area to the clipboard
    $ screencapture -ic
    ~ paste
    ? Take a screenshot after a delay, in seconds
    $ screencapture -T {{5}} {{file.png}}
    ~ timer wait
    ? Capture a fixed rectangle
    $ screencapture -R {{0,0,800,600}} {{file.png}}
    ~ region coordinates
    ? Save as a JPEG
    $ screencapture -t jpg {{file.jpg}}
    ~ format
    ? Include the mouse pointer
    $ screencapture -C {{file.png}}
    ~ cursor
    ? Capture only the main display
    $ screencapture -m {{file.png}}
    ~ monitor

    # --- sips ----------------------------------------------------------------
    prog sips | Resize, convert and inspect images
    use sips [options] file ...
    tags image resize convert photo png jpeg heic rotate crop macos
    ? Show the width and height of an image
    $ sips -g pixelWidth -g pixelHeight {{image}}
    ~ size dimensions
    ? Show every property of an image
    $ sips -g all {{image}}
    ~ metadata dpi
    ? Shrink an image to fit in a size, into a new file
    $ sips -Z {{1024}} {{image}} --out {{new_image}}
    ~ resize scale thumbnail
    ? Shrink an image in place
    $ sips -Z {{1024}} {{image}}
    ~ overwrite
    ? Resize every JPEG in a folder into another folder
    $ sips -Z {{1024}} *.jpg --out {{folder}}
    ~ batch many
    ? Resize to an exact height and width
    $ sips -z {{600}} {{800}} {{image}} --out {{new_image}}
    ~ stretch
    ? Convert an image to another format
    $ sips -s format {{jpeg}} {{image}} --out {{new_image}}
    ~ png heic jpg
    ? Convert to JPEG at a chosen quality
    $ sips -s format jpeg -s formatOptions {{70}} {{image}} --out {{new_image}}
    ~ compress smaller
    ? Rotate an image
    $ sips -r {{90}} {{image}} --out {{new_image}}
    ~ turn
    ? Flip an image
    $ sips -f {{horizontal}} {{image}} --out {{new_image}}
    ~ mirror
    ? Crop an image to a height and width
    $ sips -c {{400}} {{400}} {{image}} --out {{new_image}}
    ~ cut square
    ? Set the resolution
    $ sips -s dpiHeight {{72}} -s dpiWidth {{72}} {{image}}
    ~ ppi

    # --- uniq ----------------------------------------------------------------
    prog uniq | Collapse or count repeated lines
    use uniq [options] [input [output]]
    tags text lines duplicates count sort pipe
    ? Remove repeated lines that sit next to each other
    $ uniq {{file}}
    ~ duplicates dedupe
    ? Remove every repeated line, even far apart
    $ sort {{file}} | uniq
    ~ unique distinct
    ? Count how many times each line appears
    $ sort {{file}} | uniq -c
    ~ frequency tally
    ? Show the most common lines first
    $ sort {{file}} | uniq -c | sort -rn | head
    ~ top popular
    ? Show only the lines that are repeated
    $ sort {{file}} | uniq -d
    ~ duplicates
    ? Show only the lines that appear once
    $ sort {{file}} | uniq -u
    ~ singles
    ? Show the repeated lines with their counts
    $ sort {{file}} | uniq -cd
    ~ duplicates tally
    ? Write the result to a new file
    $ uniq {{file}} {{new_file}}
    ~ save output

    # --- cut -----------------------------------------------------------------
    prog cut | Keep chosen columns or characters of each line
    use cut [options] [file ...]
    tags text columns fields csv pipe
    ? Keep one column of a CSV file
    $ cut -d , -f 1 {{file}}
    ~ field comma
    ? Keep several columns
    $ cut -d , -f 1,3 {{file}}
    ~ fields
    ? Keep a range of columns
    $ cut -d , -f 2-4 {{file}}
    ~ span
    ? Keep one tab-separated column
    $ cut -f {{2}} {{file}}
    ~ tsv
    ? List the user names on this Mac
    $ cut -d : -f 1 /etc/passwd
    ~ accounts colon
    ? Keep the first characters of each line
    $ cut -c 1-{{10}} {{file}}
    ~ width prefix
    ? Keep everything from a character on
    $ cut -c {{5}}- {{file}}
    ~ skip start
    ? Keep one word of each line a command prints
    $ {{command}} | cut -d ' ' -f 1
    ~ pipe space

    # --- echo ----------------------------------------------------------------
    prog echo | Print text
    use echo [-n] [text ...]
    tags text print output variable shell file
    ? Print some text
    $ echo "{{text}}"
    ~ say show
    ? Print it without the newline at the end
    $ echo -n "{{text}}"
    ~ no trailing
    ? Print a blank line
    $ echo
    ~ empty space
    ? Print the value of a variable
    $ echo "$HOME"
    ~ environment
    ? Print each folder of the PATH on its own line
    $ echo "$PATH" | tr ':' '\n'
    ~ list
    ? Print the exit status of the last command
    $ echo $?
    ~ result success fail
    ? Write text to a file, replacing what is there
    $ echo "{{text}}" > {{file}}
    ~ save overwrite
    ? Add a line to the end of a file
    $ echo "{{text}}" >> {{file}}
    ~ append
    ? Send text into another command
    $ echo "{{text}}" | {{command}}
    ~ pipe input
    ? List the files a pattern matches
    $ echo {{*.txt}}
    ~ glob wildcard

    # --- nmap ----------------------------------------------------------------
    prog nmap | Scan networks for live hosts, open ports and services
    use nmap [scan type] [options] <targets>
    tags network scanner ports security discovery hosts
    sec Find hosts
    ? Scan the most common ports of one host
    $ nmap {{host}}
    ~ port scan basic
    ? List the live hosts on a network, without scanning ports
    $ nmap -sn {{network}}
    ~ ping sweep discover who is online
    ? Scan a host that does not answer pings
    $ nmap -Pn {{host}}
    ~ blocked firewall skip discovery
    ? List what the targets resolve to, without scanning them
    $ nmap -sL {{network}}
    ~ dns names reverse
    sec Ports
    ? Scan every port
    $ nmap -p- {{host}}
    ~ all 65535 full
    ? Scan only certain ports
    $ nmap -p 22,80,443 {{host}}
    ~ specific selected
    ? Scan only the most common ports, quickly
    $ nmap -F {{host}}
    ~ fast hundred
    ? Scan with a SYN scan (needs root)
    $ sudo nmap -sS {{host}}
    ~ stealth half open
    ? Scan UDP ports (slow, needs root)
    $ sudo nmap -sU {{host}}
    ~ dns snmp
    sec Services and systems
    ? Find out which service and version runs on each open port
    $ nmap -sV {{host}}
    ~ banner detect software
    ? Guess the operating system (needs root)
    $ sudo nmap -O {{host}}
    ~ os fingerprint
    ? Scan with OS, version and script detection and a traceroute
    $ nmap -A {{host}}
    ~ aggressive everything thorough
    sec Scripts
    ? Run the default scripts
    $ nmap -sC {{host}}
    ~ nse safe default
    ? Check a host for known vulnerabilities
    $ nmap --script vuln {{host}}
    ~ cve exploit weakness
    sec Output and speed
    ? Save the results in all three formats
    $ nmap -oA {{basename}} {{host}}
    ~ xml grepable normal save
    ? Show only the open ports
    $ nmap --open {{host}}
    ~ filter results
    ? Scan faster on a network you trust
    $ nmap -T4 {{host}}
    ~ speed timing quick

    # --- tshark --------------------------------------------------------------
    prog tshark | Capture and analyse network packets in the terminal
    use tshark [options]
    tags wireshark packets pcap capture network sniffer
    sec Capture
    ? List the interfaces you can capture on
    $ tshark -D
    ~ network cards devices
    ? Capture packets on an interface
    $ tshark -i {{interface}}
    ~ sniff live
    ? Stop after a set number of packets
    $ tshark -i {{interface}} -c {{count}}
    ~ limit count
    ? Capture only some traffic, with a capture filter
    $ tshark -i {{interface}} -f "port {{port}}"
    ~ bpf filter port host
    ? Save a capture to a file
    $ tshark -i {{interface}} -w {{file}}.pcapng
    ~ write record pcap
    ? Capture for a set time, then stop
    $ tshark -i {{interface}} -a duration:{{seconds}} -w {{file}}.pcapng
    ~ timed duration autostop
    sec Read
    ? Read a capture file
    $ tshark -r {{file}}
    ~ open pcap
    ? Show only the packets that match a display filter
    $ tshark -r {{file}} -Y "{{filter}}"
    ~ http dns
    ? Show the full details of every packet
    $ tshark -r {{file}} -V
    ~ verbose layers
    ? Add a hex dump of every packet
    $ tshark -r {{file}} -x
    ~ bytes raw
    sec Extract
    ? Print chosen fields as columns
    $ tshark -r {{file}} -T fields -e ip.src -e ip.dst
    ~ csv columns addresses
    ? Write the packets as JSON
    $ tshark -r {{file}} -T json
    ~ export convert
    ? Save the files found in HTTP traffic
    $ tshark -r {{file}} --export-objects http,{{folder}}
    ~ objects export
    sec Statistics
    ? Count the conversations between hosts
    $ tshark -r {{file}} -q -z conv,tcp
    ~ endpoints talkers
    ? Show traffic over time in one-second steps
    $ tshark -r {{file}} -q -z io,stat,1
    ~ throughput rate graph

    # --- wireshark -----------------------------------------------------------
    prog wireshark | Capture and analyse network packets in a window
    use wireshark [options] [file]
    tags packets pcap capture network gui analyzer
    sec Open
    ? Open a capture file
    $ wireshark {{file}}
    ~ pcap view
    ? Open a file with a display filter already applied
    $ wireshark -r {{file}} -Y "{{filter}}"
    ~ prefilter
    ? Open a file and jump to the first packet that matches
    $ wireshark -r {{file}} -J "{{filter}}"
    ~ go to first
    ? Open a file without resolving names
    $ wireshark -n {{file}}
    ~ dns faster
    sec Capture
    ? List the interfaces you can capture on
    $ wireshark -D
    ~ network cards devices
    ? Start capturing on an interface straight away
    $ wireshark -k -i {{interface}}
    ~ sniff live
    ? Start capturing with a capture filter
    $ wireshark -k -i {{interface}} -f "port {{port}}"
    ~ bpf filter port host
    ? Capture and save to a file
    $ wireshark -k -i {{interface}} -w {{file}}.pcapng
    ~ record write
    sec Setup
    ? Start with a configuration profile
    $ wireshark -C {{profile}}
    ~ settings preferences

    """#
}
