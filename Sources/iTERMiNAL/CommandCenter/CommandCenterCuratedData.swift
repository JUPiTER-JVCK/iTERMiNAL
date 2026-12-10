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

    sec With other commands
    ? Count commits by author
    $ git log --format='%an' | sort | uniq -c | sort -rn
    ? Delete branches that are already merged
    $ git branch --merged | grep -v '\*' | xargs -n 1 git branch -d
    ? Search every tracked file
    $ git ls-files | xargs grep -n "{{TODO}}"
    ? Copy the current commit's ID
    $ git rev-parse HEAD | pbcopy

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

    sec With other commands
    ? List the five largest files here
    $ ls -lS | head -n 6
    ? Count the files in this folder
    $ ls -1 | wc -l
    ? Show only the folders
    $ ls -l | grep '^d'
    ? Open the most recently changed file
    $ ls -t | head -n 1 | xargs open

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

    sec With other commands
    ? Join files, sort them and drop repeats
    $ cat {{file1}} {{file2}} | sort -u
    ? Number the lines that match
    $ cat {{file}} | grep -n "{{text}}"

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

    sec With other commands
    ? Preview the start of every text file
    $ head -n 3 *.txt
    ? Show lines 11 to 20
    $ head -n 20 {{file}} | tail -n 10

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

    sec With other commands
    ? Follow a log, showing only errors
    $ tail -f {{file}} | grep --line-buffered ERROR
    ? Skip the heading row, then sort
    $ tail -n +2 {{data.csv}} | sort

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

    sec With other commands
    ? Count running processes
    $ ps aux | wc -l
    ? Count the files that mention something
    $ grep -rl "{{text}}" . | wc -l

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

    sec With other commands
    ? Show the ten most common lines
    $ sort {{file}} | uniq -c | sort -rn | head
    ? Find lines that two files share
    $ sort {{file1}} {{file2}} | uniq -d
    ? Sort folders by how much space they use
    $ du -sh * | sort -rh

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

    sec With other commands
    ? Count how often each matching line appears
    $ grep -h "ERROR" *.log | sort | uniq -c | sort -rn
    ? List the files that mention something, then open them
    $ grep -rl "{{text}}" {{folder}} | xargs open
    ? Search a command's output, keeping the heading line
    $ ps aux | grep -E "PID|{{node}}"
    ? Search compressed logs
    $ gzcat {{file.gz}} | grep -n "{{ERROR}}"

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

    sec With other commands
    ? Replace text across many files
    $ grep -rl "{{old}}" . | xargs sed -i '' 's/{{old}}/{{new}}/g'
    ? Strip leading spaces from another command's output
    $ wc -l *.txt | sed 's/^ *//'
    ? Copy a tidied version of a file to the clipboard
    $ sed '/^$/d' {{file}} | pbcopy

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

    sec With other commands
    ? Delete every .log file, safely handling spaces in names
    $ find . -name '*.log' -print0 | xargs -0 rm
    ? Count the lines in every Swift file
    $ find . -name '*.swift' -print0 | xargs -0 wc -l
    ? List files by size, largest first
    $ find . -type f -exec du -h {} + | sort -rh | head
    ? Archive only the text files
    $ find . -name '*.txt' -print0 | tar -czf texts.tar.gz --null -T -
    ? See which file types a folder holds
    $ find . -type f | sed 's/.*\.//' | sort | uniq -c | sort -rn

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

    sec With other commands
    ? List an archive and search for a file in it
    $ tar -tzf {{archive.tar.gz}} | grep "{{name}}"
    ? Back up a folder with today's date in the name
    $ tar -czf backup-$(date +%F).tar.gz {{folder}}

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

    sec With other commands
    ? Zip only the files git tracks
    $ git ls-files | zip {{source.zip}} -@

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

    sec With other commands
    ? Find the ten biggest things in your home folder
    $ du -sh ~/* 2>/dev/null | sort -rh | head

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

    sec With other commands
    ? Warn when a disk is nearly full
    $ df -h / | awk 'NR==2 {print $5}'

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

    sec With other commands
    ? Turn JSON into CSV
    $ jq -r '.[] | [.id, .name] | @csv' {{data.json}}
    ? Format the JSON on your clipboard
    $ pbpaste | jq . | pbcopy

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

    sec With other commands
    ? Pull one field out of a JSON reply
    $ curl -s {{url}} | jq '.{{name}}'
    ? Download and unpack in one step
    $ curl -sL {{url}} | tar -xz
    ? Show only the HTTP status code
    $ curl -s -o /dev/null -w '%{http_code}\n' {{url}}
    ? Copy a web reply to the clipboard
    $ curl -s {{url}} | pbcopy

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

    sec With other commands
    ? Run a command remotely and filter it here
    $ ssh {{user}}@{{host}} 'ps aux' | grep {{nginx}}
    ? Copy a folder over SSH without a temporary file
    $ tar -cz {{folder}} | ssh {{user}}@{{host}} 'tar -xz -C {{/destination}}'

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

    sec With other commands
    ? Open every PDF in this folder
    $ find . -maxdepth 1 -name '*.pdf' -print0 | xargs -0 open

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

    sec With other commands
    ? Save the list of what you have installed
    $ brew list --formula > {{packages.txt}}
    ? Reinstall from that list
    $ cat {{packages.txt}} | xargs brew install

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

    sec With other commands
    ? Remove every stopped container
    $ docker ps -aq -f status=exited | xargs docker rm
    ? Find errors in a container's log
    $ docker logs {{container}} 2>&1 | grep -i error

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

    sec With other commands
    ? End every process matching a name
    $ pgrep {{node}} | xargs kill
    ? Compress each log separately, four at a time
    $ find . -name '*.log' -print0 | xargs -0 -P 4 -n 1 gzip
    ? Download every address listed in a file
    $ cat {{urls.txt}} | xargs -n 1 curl -O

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

    sec With other commands
    ? Show the busiest processes
    $ ps aux | sort -rn -k 3 | head -n 5 | awk '{print $3, $11}'
    ? Total the sizes from a long listing
    $ ls -l | awk '{sum += $5} END {print sum}'
    ? Pick a column, then count what is in it
    $ awk -F , '{print $2}' {{data.csv}} | sort | uniq -c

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

    sec With other commands
    ? Find the process using the most memory
    $ ps aux | sort -rn -k 4 | head -n 5
    ? Count processes for each user
    $ ps aux | awk 'NR>1 {print $1}' | sort | uniq -c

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

    sec With other commands
    ? Stop whatever is using a port, after seeing what it is
    $ lsof -i :{{3000}} && lsof -ti :{{3000}} | xargs kill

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

    sec With other commands
    ? See which program is listening on a port, with its details
    $ lsof -ti :{{3000}} | xargs ps -p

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

    sec With other commands
    ? Find large videos anywhere on the Mac
    $ mdfind 'kMDItemContentTypeTree == public.movie' | xargs -I {} du -h {}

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

    sec With other commands
    ? Turn a list into one comma-separated line
    $ ls | tr '\n' ','
    ? Show your PATH one folder per line
    $ echo $PATH | tr ':' '\n'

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

    sec With other commands
    ? Count errors from the last hour by process
    $ log show --last 1h --predicate 'messageType == error' --style compact | awk '{print $4}' | sort | uniq -c | sort -rn | head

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

    sec With other commands
    ? Add a time stamp to each line of output
    $ {{command}} | while read line; do echo "$(date +%T) $line"; done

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

    sec With other commands
    ? Watch output and save it at the same time
    $ {{command}} | tee {{output.log}} | grep ERROR
    ? Save the middle step of a pipeline
    $ sort {{file}} | tee {{sorted.txt}} | uniq -c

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

    sec With other commands
    ? Find your local IP address
    $ ifconfig en0 | grep 'inet ' | awk '{print $2}'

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

    sec With other commands
    ? See which ports are waiting for connections
    $ netstat -an | grep LISTEN | sort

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

    sec With other commands
    ? Read the clipboard aloud
    $ pbpaste | say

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

    sec With other commands
    ? Count the most frequent words in a file
    $ tr -s ' ' '\n' < {{file}} | sort | uniq -c | sort -rn | head
    ? Count visitors by address in a log
    $ awk '{print $1}' {{access.log}} | sort | uniq -c | sort -rn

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

    sec With other commands
    ? List user names and their shells
    $ grep -v '^#' /etc/passwd | cut -d : -f 1,7
    ? Count the file endings in a folder
    $ ls | cut -s -d . -f 2 | sort | uniq -c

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

    prog rmdir | Remove folders, but only if they are empty
    use rmdir [-pv] <folder> ...
    tags empty folder
    sec Everyday
    ? Remove one empty folder
    $ rmdir {{folder}}
    ? Remove several empty folders at once
    $ rmdir {{folder1}} {{folder2}}
    ? Remove a nested chain of empty folders
    $ rmdir -p {{parent}}/{{child}}
    ? Show each folder as it goes
    $ rmdir -v {{folder}}
    ? Clear out every empty folder below this one
    $ find . -type d -empty -delete
    ~ prune tidy

    prog file | Work out what kind of file something is, whatever it is named
    use file [-bIL] <file> ...
    tags type format detect mime identify
    sec Everyday
    ? Say what a file really is
    $ file {{file}}
    ~ kind format
    ? Get the MIME type, as a web server would
    $ file --mime-type {{file}}
    ? Check everything in this folder
    $ file *
    ? Print just the answer, without the name
    $ file -b {{file}}
    ? Look inside a compressed file
    $ file -z {{archive.gz}}
    sec With other commands
    ? Count how many files of each kind are here
    $ file -b * | sort | uniq -c | sort -rn
    ? Find the images in a folder, even misnamed ones
    $ find . -type f -exec file --mime-type {} + | grep image/

    prog readlink | Show where a symbolic link points
    use readlink [-fn] <link> ...
    tags symlink alias target
    sec Everyday
    ? Show what a link points to
    $ readlink {{link}}
    ? Follow a chain of links to the real file
    $ readlink -f {{link}}
    ? Copy the target to the clipboard, with no newline
    $ readlink -n {{link}} | pbcopy
    ? Find which real program a command runs
    $ readlink -f "$(which {{command}})"

    prog realpath | Turn a short or relative path into the full one
    use realpath [-q] <path> ...
    tags absolute full path resolve
    sec Everyday
    ? Print a file's full path
    $ realpath {{file}}
    ? Print the full path of the current folder, following links
    $ realpath .
    ? Copy a file's full path to the clipboard
    $ realpath {{file}} | tr -d '\n' | pbcopy
    ? Print full paths for every matching file
    $ realpath *.{{ext}}

    prog mktemp | Make a temporary file or folder with a name nothing else is using
    use mktemp [-d] [-t prefix] [template]
    tags temporary tmp scratch
    sec Everyday
    ? Make a temporary file and print its path
    $ mktemp
    ? Make a temporary folder
    $ mktemp -d
    ? Make one with a name you will recognise
    $ mktemp -t {{myscript}}
    sec In scripts
    ? Keep the path in a variable
    $ tmp=$(mktemp)
    ? Delete it automatically when the script ends
    $ tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT

    prog chflags | Lock files, or hide them from Finder
    use chflags [-R] <flags> <file> ...
    tags hidden locked immutable finder
    sec Hide
    ? Hide a file or folder from Finder
    $ chflags hidden {{file}}
    ? Show it again
    $ chflags nohidden {{file}}
    ? Make your Library folder visible
    $ chflags nohidden ~/Library
    sec Lock
    ? Lock a file so it cannot be changed or deleted
    $ chflags uchg {{file}}
    ? Unlock it
    $ chflags nouchg {{file}}
    ? Unlock everything inside a folder
    $ chflags -R nouchg {{folder}}
    sec Check
    ? See which flags a file has
    $ ls -lO {{file}}

    prog chgrp | Change which group owns a file
    use chgrp [-R] <group> <file> ...
    tags group ownership
    sec Everyday
    ? Give a file to a group
    $ chgrp {{admin}} {{file}}
    ? Give a folder and everything in it to a group
    $ chgrp -R {{admin}} {{folder}}
    ? Show each file as it changes
    $ chgrp -v {{admin}} {{file}}
    ? See which groups you can use
    $ id -Gn

    prog umask | Choose who can read the files you create from now on
    use umask [-S] [mask]
    tags default access mask zsh builtin
    sec Everyday
    ? Show the current mask
    $ umask
    ? Show it in letters
    $ umask -S
    ? New files readable by everyone, writable only by you
    $ umask 022
    ? New files private to you
    $ umask 077

    prog ditto | Copy folders or make zips the way macOS does
    use ditto [options] <source> ... <destination>
    tags clone mac metadata resource fork archive
    sec Copy
    ? Copy a folder with all its Mac metadata
    $ ditto {{folder}} {{copy}}
    ? Merge one folder into another, listing each file
    $ ditto -V {{folder}} {{destination}}
    sec Zip like Finder
    ? Make a zip the way Finder's Compress does
    $ ditto -c -k --sequesterRsrc --keepParent {{folder}} {{archive.zip}}
    ? Unpack a zip
    $ ditto -x -k {{archive.zip}} {{folder}}
    ? Zip an app before notarising it
    $ ditto -c -k --keepParent {{MyApp.app}} {{MyApp.zip}}

    prog mdls | See what Spotlight knows about a file
    use mdls [-name <attribute>] <file> ...
    tags metadata spotlight attributes exif
    sec Everyday
    ? Show everything Spotlight knows about a file
    $ mdls {{file}}
    ? Get an image's width and height
    $ mdls -name kMDItemPixelWidth -name kMDItemPixelHeight {{image}}
    ? Print an app's bundle identifier
    $ mdls -name kMDItemCFBundleIdentifier -raw {{/Applications/Safari.app}}
    ? See where a download came from
    $ mdls -name kMDItemWhereFroms {{file}}
    sec With other commands
    ? Find a file's creation date among its metadata
    $ mdls {{file}} | grep -i date

    prog cmp | Check whether two files are exactly the same
    use cmp [-ls] <file1> <file2>
    tags binary identical byte equal
    sec Everyday
    ? Find the first place two files differ
    $ cmp {{file1}} {{file2}}
    ~ same compare
    ? Just say whether they match
    $ cmp -s {{file1}} {{file2}} && echo same || echo different
    ? List every byte that differs
    $ cmp -l {{file1}} {{file2}}
    ? Compare only the first kilobyte
    $ cmp -n 1024 {{file1}} {{file2}}

    prog comm | Compare two sorted lists line by line
    use comm [-123i] <file1> <file2>
    tags common unique set intersection lists
    sec Everyday
    ? Show three columns: only first, only second, both
    $ comm {{sorted1}} {{sorted2}}
    ? Lines in both files
    $ comm -12 {{sorted1}} {{sorted2}}
    ? Lines only in the first file
    $ comm -23 {{sorted1}} {{sorted2}}
    ? Lines only in the second file
    $ comm -13 {{sorted1}} {{sorted2}}
    sec With other commands
    ? Compare two files that are not sorted yet
    $ comm -12 <(sort {{file1}}) <(sort {{file2}})

    prog shasum | Check a download has not been damaged or swapped
    use shasum [-a 256] <file> ...
    tags checksum sha256 hash verify integrity
    sec Everyday
    ? Print a file's SHA-256
    $ shasum -a 256 {{file}}
    ~ fingerprint
    ? Check a file against the value a website gave
    $ echo "{{hash}}  {{file}}" | shasum -a 256 -c
    ? Save checksums for a set of files
    $ shasum -a 256 *.{{dmg}} > SHA256SUMS
    ? Check them later
    $ shasum -a 256 -c SHA256SUMS
    sec With other commands
    ? Checksum some text
    $ printf %s "{{text}}" | shasum -a 256

    prog md5 | Print a quick fingerprint of a file
    use md5 [-qr] <file> ...
    tags md5sum checksum hash fingerprint
    sec Everyday
    ? Print a file's MD5
    $ md5 {{file}}
    ? Print just the checksum
    $ md5 -q {{file}}
    ? Checksum some text
    $ md5 -s "{{text}}"
    ? Check a file against a known value
    $ md5 -c {{hash}} {{file}}
    sec With other commands
    ? Find duplicate files by content
    $ md5 -r * | sort

    prog split | Cut a big file into smaller ones
    use split [-l lines | -b size] <file> [prefix]
    tags chunk pieces divide
    sec Everyday
    ? Split every 1000 lines
    $ split -l 1000 {{file}} {{part_}}
    ? Split into pieces of 100 MB
    $ split -b 100m {{file}} {{part_}}
    ? Split into four equal pieces
    $ split -n 4 {{file}} {{part_}}
    ? Number the pieces instead of lettering them
    $ split -d -l 500 {{file}} {{part_}}
    sec Put back together
    ? Join the pieces into one file again
    $ cat {{part_}}* > {{file}}

    prog nl | Add line numbers to text
    use nl [-b a] [file]
    tags number lines
    sec Everyday
    ? Number the non-empty lines
    $ nl {{file}}
    ? Number every line, blank ones too
    $ nl -b a {{file}}
    ? Pad the numbers with zeros
    $ nl -n rz -w 3 {{file}}
    ? Use a colon after each number
    $ nl -s ': ' {{file}}
    sec With other commands
    ? Number search results
    $ grep "{{text}}" {{file}} | nl

    prog od | Look at the raw bytes of a file
    use od [-c] [-t type] [file]
    tags octal dump bytes binary
    sec Everyday
    ? Show a file as characters, revealing tabs and newlines
    $ od -c {{file}}
    ? Show each byte in hex
    $ od -A x -t x1 {{file}}
    ? Show only the first 16 bytes
    $ od -N 16 -c {{file}}
    ? See invisible characters in some text
    $ printf '{{a}}\t{{b}}\n' | od -c

    prog xxd | Dump a file as hex, and turn hex back into a file
    use xxd [-r] [-p] <file>
    tags hex dump binary
    sec Everyday
    ? Show a file in hex with the text alongside
    $ xxd {{file}}
    ? Check the first bytes, which often name the file type
    $ xxd -l 16 {{file}}
    ? Print plain hex
    $ xxd -p {{file}}
    ? Turn plain hex back into bytes
    $ echo "{{68656c6c6f}}" | xxd -r -p
    ? Show bytes as bits
    $ xxd -b -l 8 {{file}}

    prog hexdump | Read a binary file as hex
    use hexdump [-C] [file]
    tags hex binary bytes hd
    sec Everyday
    ? Show hex with readable text alongside
    $ hexdump -C {{file}}
    ? Look at just the start of a file
    $ hexdump -C -n 64 {{file}}
    ? Skip the first 512 bytes
    $ hexdump -C -s 512 -n 64 {{file}}
    ? Print bytes as a continuous hex string
    $ hexdump -v -e '1/1 "%02x"' {{file}}

    prog strings | Find the readable text inside programs and data files
    use strings [-n length] <file>
    tags binary text extract
    sec Everyday
    ? Show the text inside a binary
    $ strings {{file}}
    ? Only strings of eight characters or more
    $ strings -n 8 {{file}}
    ? Show where each one sits in the file
    $ strings -t x {{file}}
    sec With other commands
    ? Look for web addresses inside a program
    $ strings {{/usr/bin/curl}} | grep https
    ? Search for a version number
    $ strings {{file}} | grep -i version

    prog paste | Put files side by side, or squash lines into one
    use paste [-s] [-d list] <file> ...
    tags merge columns join lines
    sec Everyday
    ? Put two files next to each other
    $ paste {{file1}} {{file2}}
    ? Separate them with a comma
    $ paste -d , {{file1}} {{file2}}
    ? Join every line of a file with commas
    $ paste -s -d , {{file}}
    sec With other commands
    ? Turn a list into two columns
    $ ls | paste - -
    ? Add up a column of numbers
    $ cut -d , -f {{2}} {{file}} | paste -s -d + - | bc

    prog join | Merge two files on a column they share, like a database join
    use join [-t char] <file1> <file2>
    tags merge match key database
    sec Everyday
    ? Match two files on their first column
    $ join {{sorted1}} {{sorted2}}
    ? Join two comma-separated files
    $ join -t , {{sorted1.csv}} {{sorted2.csv}}
    ? Keep lines from the first file that have no match
    $ join -a 1 {{sorted1}} {{sorted2}}
    ? Show only the lines that did not match
    $ join -v 1 {{sorted1}} {{sorted2}}
    sec With other commands
    ? Sort both files as they are joined
    $ join <(sort {{file1}}) <(sort {{file2}})

    prog column | Turn messy text into a neat table
    use column -t [-s sep] [file]
    tags table align pretty csv
    sec Everyday
    ? Line up columns separated by spaces
    $ column -t {{file}}
    ? Show a CSV file as a table
    $ column -t -s , {{file.csv}}
    ? Make the list of users readable
    $ column -t -s : /etc/passwd
    sec With other commands
    ? Tidy the output of another command
    $ mount | column -t

    prog fold | Wrap long lines to a set width
    use fold [-s] [-w width] [file]
    tags wrap width lines
    sec Everyday
    ? Wrap at 80 characters
    $ fold {{file}}
    ? Wrap at 60, without splitting words
    $ fold -s -w 60 {{file}}
    ? Print one character per line
    $ echo "{{text}}" | fold -w 1
    ? Wrap a very long line of data
    $ fold -w {{32}} {{file}}

    prog rev | Flip each line back to front
    use rev [file]
    tags reverse backwards mirror
    sec Everyday
    ? Reverse every line of a file
    $ rev {{file}}
    ? Reverse some text
    $ echo "{{text}}" | rev
    ? Get the last field of each line
    $ rev {{file}} | cut -d / -f 1 | rev
    ? Check whether a word is a palindrome
    $ test "$(echo {{word}} | rev)" = "{{word}}" && echo yes

    prog iconv | Convert a text file from one character encoding to another
    use iconv -f <from> -t <to> <file>
    tags encoding utf8 charset convert
    sec Everyday
    ? Convert Latin-1 to UTF-8
    $ iconv -f ISO-8859-1 -t UTF-8 {{file}} > {{converted}}
    ? Convert a Windows UTF-16 file
    $ iconv -f UTF-16 -t UTF-8 {{file}} > {{converted}}
    ? Strip accents, leaving plain letters
    $ iconv -f UTF-8 -t ASCII//TRANSLIT {{file}}
    ? List every encoding available
    $ iconv -l

    prog textutil | Convert Word, RTF, HTML and text documents without opening them
    use textutil -convert <format> <file> ...
    tags convert docx rtf html document
    sec Convert
    ? Turn a Word document into plain text
    $ textutil -convert txt {{file.docx}}
    ? Turn it into a web page
    $ textutil -convert html {{file.docx}}
    ? Turn text into Word
    $ textutil -convert docx {{file.txt}}
    sec Combine and inspect
    ? Join several documents into one
    $ textutil -cat docx {{one.docx}} {{two.docx}} -output {{all.docx}}
    ? Read a document right in the terminal
    $ textutil -convert txt -stdout {{file.docx}}
    ? Show a document's details
    $ textutil -info {{file.rtf}}

    prog printf | Print text with exact control over layout
    use printf <format> [value] ...
    tags format print string zsh builtin
    sec Everyday
    ? Print text followed by a new line
    $ printf '%s\n' "{{text}}"
    ? Print one value per line
    $ printf '%s\n' {{one}} {{two}} {{three}}
    ? Pad a number with zeros
    $ printf '%05d\n' {{42}}
    ? Show two decimal places
    $ printf '%.2f\n' {{3.14159}}
    ? Line up two columns
    $ printf '%-10s %5s\n' {{name}} {{size}}
    ? Copy text with no newline at the end
    $ printf %s "{{text}}" | pbcopy

    prog seq | Count from one number to another
    use seq [first [step]] last
    tags numbers sequence count range loop
    sec Everyday
    ? Count from 1 to 10
    $ seq 10
    ? Count from 5 to 15
    $ seq 5 15
    ? Count down in twos
    $ seq 10 -2 0
    ? Pad with zeros
    $ seq -w 1 10
    sec With other commands
    ? Run something several times
    $ for i in $(seq 5); do echo "{{run}} $i"; done
    ? Make a set of numbered files
    $ seq 3 | xargs -I {} touch file{}.txt

    prog bc | A calculator you can pipe sums into
    use bc [-l] [file]
    tags calculator math arithmetic
    sec Everyday
    ? Do a sum
    $ echo "{{12 * 7}}" | bc
    ? Divide, keeping two decimal places
    $ echo "scale=2; {{10}} / {{3}}" | bc
    ? Use square roots and other functions
    $ echo "sqrt({{144}})" | bc -l
    ? Convert decimal to binary
    $ echo "obase=2; {{42}}" | bc
    ? Convert hex to decimal
    $ echo "ibase=16; {{FF}}" | bc

    prog patch | Apply the changes in a diff to your files
    use patch [-p num] < <patchfile>
    tags diff apply changes
    sec Everyday
    ? Make a patch from two versions of a file
    $ diff -u {{old}} {{new}} > {{change.patch}}
    ? Apply a patch to a file
    $ patch {{file}} < {{change.patch}}
    ? Check it will apply before touching anything
    $ patch --dry-run -p1 < {{change.patch}}
    ? Apply a patch made by git
    $ patch -p1 < {{change.patch}}
    ? Undo a patch
    $ patch -R -p1 < {{change.patch}}

    prog vim | The terminal text editor that is on every Mac and server
    use vim [options] <file> ...
    tags vi editor text edit
    sec Open and quit
    ? Edit a file
    $ vim {{file}}
    ? Open a file at a particular line
    $ vim +{{42}} {{file}}
    ? Open without being able to change it
    $ vim -R {{file}}
    ? Compare two files side by side
    $ vim -d {{file1}} {{file2}}
    sec Troubleshooting
    ? Start with no settings or plugins
    $ vim -u NONE {{file}}
    ? Recover work after a crash
    $ vim -r {{file}}
    ? Open at the first place a word appears
    $ vim +/{{word}} {{file}}

    prog nano | A beginner-friendly text editor
    use nano [file]
    tags pico editor text edit
    sec Everyday
    ? Edit a file (Control-O saves, Control-X quits)
    $ nano {{file}}
    ? Open at a particular line
    $ nano +{{42}} {{file}}
    ? Edit without wrapping long lines
    $ nano -w {{file}}
    ? Look without changing anything
    $ nano -v {{file}}

    prog gzip | Compress single files into .gz
    use gzip [-dkr] <file> ...
    tags compress gz zip shrink
    sec Compress
    ? Compress a file, replacing it with a .gz
    $ gzip {{file}}
    ? Compress but keep the original
    $ gzip -k {{file}}
    ? Squeeze as small as possible
    $ gzip -9 {{file}}
    sec Unpack and inspect
    ? Unpack a .gz file
    $ gzip -d {{file.gz}}
    ? See how much space was saved
    $ gzip -l {{file.gz}}
    ? Check an archive is not damaged
    $ gzip -t {{file.gz}}
    sec With other commands
    ? Compress what another command prints
    $ {{command}} | gzip > {{output.gz}}

    prog gunzip | Unpack .gz files
    use gunzip [-kc] <file.gz> ...
    tags decompress extract gz unpack
    sec Everyday
    ? Unpack a file
    $ gunzip {{file.gz}}
    ? Unpack and keep the .gz
    $ gunzip -k {{file.gz}}
    ? Read the contents without unpacking
    $ gunzip -c {{file.gz}}
    sec With other commands
    ? Search inside a compressed log
    $ gunzip -c {{file.gz}} | grep "{{milk}}"

    prog bzip2 | Compress files into .bz2
    use bzip2 [-dk] <file> ...
    tags compress bz2 bunzip2
    sec Everyday
    ? Compress a file
    $ bzip2 {{file}}
    ? Compress and keep the original
    $ bzip2 -k {{file}}
    ? Unpack a .bz2 file
    $ bzip2 -d {{file.bz2}}
    ? Read the contents without unpacking
    $ bzip2 -dc {{file.bz2}}

    prog xz | Compress files into .xz, the smallest common format
    use xz [-dk] <file> ...
    tags compress lzma unxz
    sec Everyday
    ? Compress a file
    $ xz {{file}}
    ? Compress and keep the original
    $ xz -k {{file}}
    ? Use every processor to go faster
    $ xz -T 0 {{file}}
    ? Unpack a .xz file
    $ xz -d {{file.xz}}
    ? See what is inside
    $ xz -l {{file.xz}}

    prog zcat | Read a compressed file without unpacking it
    use zcat <file.gz> ...
    tags gzcat read compressed
    sec Everyday
    ? Print a compressed file
    $ gzcat {{file.gz}}
    ? Read it a page at a time
    $ gzcat {{file.gz}} | less
    ? Count its lines
    $ gzcat {{file.gz}} | wc -l
    ? Search it
    $ gzcat {{file.gz}} | grep "{{milk}}"
    ? On macOS, zcat expects .Z files, so feed it a .gz like this
    $ zcat < {{file.gz}}

    prog cpio | Pack a list of files into an archive
    use cpio -o | -i [options]
    tags archive pack unpack
    sec Everyday
    ? Pack every file found under this folder
    $ find . -type f | cpio -o > {{archive.cpio}}
    ? List what is inside
    $ cpio -it < {{archive.cpio}}
    ? Unpack, creating folders as needed
    $ cpio -idv < {{archive.cpio}}
    ? Copy a tree of files into another folder
    $ find . -name "{{*.txt}}" | cpio -pd {{destination}}

    prog top | Watch what is using your processor and memory, live
    use top [-o cpu] [-n count]
    tags monitor cpu memory activity processes
    sec Watch
    ? Show processes, busiest first (q quits)
    $ top -o cpu
    ~ activity monitor slow
    ? Sort by memory use
    $ top -o mem
    ? Show only the top ten
    $ top -o cpu -n 10
    ? Watch one process
    $ top -pid {{pid}}
    sec Snapshot
    ? Print one snapshot and exit
    $ top -l 1 -n 10 -stats pid,command,cpu,mem
    ? Show just the load and memory summary
    $ top -l 1 -n 0

    prog pgrep | Find processes by name instead of reading ps output
    use pgrep [-fl] <pattern>
    tags find process id pid
    sec Everyday
    ? Find the IDs of a program's processes
    $ pgrep {{node}}
    ? Show names alongside the IDs
    $ pgrep -l {{node}}
    ? Match anything in the command line
    $ pgrep -fl {{server.js}}
    ? Find the newest matching process
    $ pgrep -n {{node}}
    sec With other commands
    ? See full details of the matches
    $ ps -p "$(pgrep -d , {{node}})"

    prog pkill | Signal every process whose name matches
    use pkill [-signal] [-f] <pattern>
    tags terminate stop by name
    sec Everyday
    ? Ask a program to quit, by name
    $ pkill {{node}}
    ? Match against the full command line
    $ pkill -f "{{server.js}}"
    ? Force it to stop
    $ pkill -9 {{node}}
    ? Ask before each one
    $ pkill -I {{node}}

    prog killall | Quit apps and processes by their exact name
    use killall [-signal] <name>
    tags quit app restart
    sec Apps
    ? Restart Finder
    $ killall Finder
    ~ refresh
    ? Restart the Dock
    $ killall Dock
    ? Restart the menu bar
    $ killall SystemUIServer
    sec Processes
    ? Quit every copy of a program
    $ killall {{node}}
    ? See what would be quit, without doing it
    $ killall -s {{node}}
    ? Force quit
    $ killall -9 {{Safari}}

    prog nice | Start a command that gives way to everything else
    use nice [-n amount] <command>
    tags priority background slow
    sec Everyday
    ? Run a heavy job without slowing the Mac down
    $ nice {{command}}
    ? Give it the lowest priority
    $ nice -n 20 {{command}}
    ? Compress in the background, politely
    $ nice -n 10 tar -czf {{archive.tar.gz}} {{folder}}
    ? Higher priority needs sudo and a negative number
    $ sudo nice -n -10 {{command}}

    prog renice | Change how much processor time a running process gets
    use renice <priority> -p <pid>
    tags priority throttle
    sec Everyday
    ? Make a running process give way
    $ renice 10 -p {{pid}}
    ? Make it as low priority as possible
    $ renice 20 -p {{pid}}
    ? Lower everything a user is running
    $ sudo renice 10 -u {{user}}
    ? Give a process more priority
    $ sudo renice -5 -p {{pid}}

    prog nohup | Let a command carry on after the terminal closes
    use nohup <command> &
    tags background detach keep running
    sec Everyday
    ? Run something that survives closing the window
    $ nohup {{command}} &
    ? Choose where its output goes
    $ nohup {{command}} > {{output.log}} 2>&1 &
    ? Watch that output
    $ tail -f {{nohup.out}}
    ? Start a web server and leave it running
    $ nohup python3 -m http.server {{8000}} &

    prog time | Time how long a command takes
    use time <command>
    tags duration benchmark speed
    sec Everyday
    ? Time a command
    $ time {{command}}
    ? Show memory use as well
    $ /usr/bin/time -l {{command}}
    ? Time a whole pipeline in zsh
    $ time ( {{command}} | sort | uniq )
    ? Compare how long a search takes
    $ time grep -r "{{text}}" {{folder}}

    prog sleep | Pause for a number of seconds
    use sleep <seconds>
    tags wait pause delay timer
    sec Everyday
    ? Wait five seconds
    $ sleep 5
    ? Wait ten minutes
    $ sleep 600
    ? Run something after a delay
    $ sleep {{60}} && {{command}}
    ? Remind yourself out loud
    $ sleep 1500 && say "Take a break"
    ? Retry until a command works
    $ until {{command}}; do sleep 2; done

    prog vm_stat | See memory statistics
    use vm_stat [-c count] [interval]
    tags memory ram pages swap
    sec Everyday
    ? Show memory statistics once
    $ vm_stat
    ? Update every two seconds
    $ vm_stat 2
    ? Take five readings a second apart
    $ vm_stat -c 5 1
    ? Check how much has been swapped
    $ vm_stat | grep -i swap

    prog sample | Find out why an app is hanging or using the processor
    use sample <pid | name> [seconds]
    tags profile hang spin stack
    sec Everyday
    ? Sample a process for five seconds
    $ sample {{pid}} 5
    ? Sample an app by name
    $ sample {{Safari}} 5
    ? Save the report to a file
    $ sample {{pid}} 10 -file {{report.txt}}
    ? Wait for an app to start, then sample it
    $ sample {{MyApp}} 5 -wait

    prog fs_usage | Watch file activity as it happens
    use fs_usage [-w] [-f filter] [process]
    tags trace files activity disk
    sec Everyday
    ? Watch which files one app opens
    $ sudo fs_usage -w -f filesys {{Safari}}
    ? Watch file paths for ten seconds
    $ sudo fs_usage -w -f pathname -t 10
    ? Watch network calls
    $ sudo fs_usage -f network {{curl}}
    ? See what programs are being started
    $ sudo fs_usage -w -f exec

    prog uname | Find out what system and processor you are on
    use uname [-amrs]
    tags system kernel architecture os
    sec Everyday
    ? Show everything about the system
    $ uname -a
    ? Check whether this Mac is Apple silicon or Intel
    $ uname -m
    ? Show the kernel version
    $ uname -r
    ? Do something only on a Mac, in a script
    $ [[ $(uname -s) == Darwin ]] && {{command}}

    prog sw_vers | Check which version of macOS you are running
    use sw_vers [--productVersion]
    tags macos version build release
    sec Everyday
    ? Show the name, version and build
    $ sw_vers
    ? Just the version number
    $ sw_vers --productVersion
    ? Just the build number
    $ sw_vers --buildVersion
    ? Copy the version to paste into a bug report
    $ sw_vers | pbcopy

    prog sysctl | Read hardware and kernel details
    use sysctl [-an] <name> ...
    tags hardware cpu memory kernel settings
    sec Hardware
    ? Show the processor model
    $ sysctl -n machdep.cpu.brand_string
    ? Count the processor cores
    $ sysctl -n hw.ncpu
    ? Show how much memory is fitted, in bytes
    $ sysctl -n hw.memsize
    ? Show the Mac's model identifier
    $ sysctl -n hw.model
    sec System
    ? Show when the Mac last started
    $ sysctl -n kern.boottime
    ? Search every setting
    $ sysctl -a | grep -i {{cpu}}

    prog system_profiler | The command line version of the System Information app
    use system_profiler [datatype]
    tags hardware info serial specs about
    sec Hardware
    ? Show model, processor, memory and serial number
    $ system_profiler SPHardwareDataType
    ? Show the displays and graphics
    $ system_profiler SPDisplaysDataType
    ? Show battery health
    $ system_profiler SPPowerDataType
    ? Show connected USB devices
    $ system_profiler SPUSBDataType
    sec Software
    ? Show the macOS version and uptime
    $ system_profiler SPSoftwareDataType
    ? List every kind of report
    $ system_profiler -listDataTypes

    prog hostname | Show the name this Mac uses on the network
    use hostname [-s]
    tags computer name network
    sec Everyday
    ? Show the full name
    $ hostname
    ? Show the short name
    $ hostname -s
    ? Show the name set in Sharing settings
    $ scutil --get ComputerName
    ? Use it in a file name
    $ tar -czf backup-$(hostname -s).tar.gz {{folder}}

    prog uptime | See how long since the last restart, and how busy the Mac is
    use uptime
    tags running since reboot load
    sec Everyday
    ? Show uptime, users and load
    $ uptime
    ? Show when the Mac last started
    $ who -b
    ? Check it every five seconds
    $ while true; do uptime; sleep 5; done
    ? Record it in a log
    $ uptime >> {{uptime.log}}

    prog w | See who is on the Mac and what they are running
    use w [-hi] [user]
    tags who users logged activity
    sec Everyday
    ? Show everyone logged in
    $ w
    ? Show one user
    $ w {{user}}
    ? Sort by idle time
    $ w -i
    ? Leave out the heading, for scripts
    $ w -h

    prog who | List the users who are logged in
    use who [-abHqu]
    tags users sessions logged in
    sec Everyday
    ? List logged-in users
    $ who
    ? Include headings and idle time
    $ who -H -u
    ? Count them
    $ who -q
    ? Show when the Mac last booted
    $ who -b

    prog whoami | Show which user you are
    use whoami
    tags user name current
    sec Everyday
    ? Print your user name
    $ whoami
    ? Use it in a path
    $ ls /Users/$(whoami)
    ? Check whether a script is running as root
    $ [[ $(whoami) == root ]] && echo "running as root"
    ? See which user sudo runs commands as
    $ sudo whoami

    prog id | Look up your user number, or another user's groups
    use id [-ugGn] [user]
    tags uid gid user groups
    sec Everyday
    ? Show your IDs and groups
    $ id
    ? Print your user number
    $ id -u
    ? List the names of your groups
    $ id -Gn
    ? Look up another user
    $ id {{user}}
    ? Print your full name
    $ id -F

    prog groups | List a user's groups
    use groups [user]
    tags group membership admin
    sec Everyday
    ? List your groups
    $ groups
    ? List another user's groups
    $ groups {{user}}
    ? Check whether you are an administrator
    $ groups | grep -w admin
    ? Show one group per line
    $ groups | tr ' ' '\n'

    prog last | Look back at who logged in, and when the Mac restarted
    use last [-n count] [user]
    tags login history reboot shutdown
    sec Everyday
    ? Show the ten most recent logins
    $ last -n 10
    ? Show restarts
    $ last reboot
    ? Show shutdowns
    $ last shutdown
    ? Show one user's logins
    $ last {{user}}

    prog arch | Run a program as Intel or Apple silicon
    use arch [-arm64 | -x86_64] <program>
    tags rosetta intel apple silicon processor
    sec Everyday
    ? Show which processor type you are running as
    $ arch
    ? Open a shell under Rosetta
    $ arch -x86_64 zsh
    ? Run one command as Intel
    $ arch -x86_64 {{command}}
    ? Force the Apple silicon version
    $ arch -arm64 {{command}}

    prog ioreg | Dig into the details of connected hardware
    use ioreg [-l] [-c class]
    tags hardware registry devices battery serial
    sec Everyday
    ? Read the battery's details
    $ ioreg -rn AppleSmartBattery
    ? Find the Mac's serial number
    $ ioreg -l | grep IOPlatformSerialNumber
    ? List USB devices
    $ ioreg -p IOUSB -w 0
    ? Show the platform information
    $ ioreg -rd1 -c IOPlatformExpertDevice

    prog iostat | Watch disk and processor activity
    use iostat [-w seconds] [-c count]
    tags disk io performance throughput
    sec Everyday
    ? Take one reading
    $ iostat
    ? Update every two seconds
    $ iostat -w 2
    ? Take five readings
    $ iostat -w 1 -c 5
    ? Watch only the disks
    $ iostat -d -w 2

    prog sudo | Run a command with administrator rights
    use sudo <command>
    tags administrator root permission superuser
    sec Everyday
    ? Run a command as administrator
    $ sudo {{command}}
    ? Run the last command again with sudo
    $ sudo !!
    ? Edit a system file safely
    $ sudo -e /etc/hosts
    ? Run a command as another user
    $ sudo -u {{user}} {{command}}
    sec Your session
    ? See what you are allowed to run
    $ sudo -l
    ? Make it ask for your password again next time
    $ sudo -k
    ? Add a line to a file only root can write
    $ echo "{{line}}" | sudo tee -a {{file}}

    prog su | Become another user in this terminal
    use su [-] [user]
    tags switch user login root
    sec Everyday
    ? Switch to another user
    $ su {{user}}
    ? Switch with their full login environment
    $ su - {{user}}
    ? Run one command as another user
    $ su {{user}} -c "{{command}}"
    ? Return to your own account
    $ exit

    prog passwd | Change your login password
    use passwd [user]
    tags password change account
    sec Everyday
    ? Change your own password
    $ passwd
    ? Reset another user's password
    $ sudo passwd {{user}}
    ? Change it in the local directory
    $ dscl . -passwd /Users/{{user}}
    ? Check which user you are first
    $ whoami

    prog chsh | Choose which shell opens when you start a terminal
    use chsh -s <shell> [user]
    tags shell default zsh bash
    sec Everyday
    ? Use zsh
    $ chsh -s /bin/zsh
    ? Use bash
    $ chsh -s /bin/bash
    ? List the shells you may use
    $ cat /etc/shells
    ? See your current shell
    $ echo $SHELL

    prog dscl | Look up users and groups on this Mac
    use dscl . <command> <path>
    tags directory users accounts groups
    sec Look up
    ? List every user account
    $ dscl . list /Users
    ? Show only real people, not system accounts
    $ dscl . list /Users UniqueID | sort -n -k 2
    ? Show everything about a user
    $ dscl . read /Users/{{user}}
    ? Find a user's home folder
    $ dscl . read /Users/{{user}} NFSHomeDirectory
    ? List the members of the admin group
    $ dscl . read /Groups/admin GroupMembership

    prog dseditgroup | Manage groups on this Mac
    use dseditgroup -o <operation> [options] <group>
    tags groups members admin
    sec Everyday
    ? Show a group and its members
    $ dseditgroup -o read {{admin}}
    ? Check whether someone is in a group
    $ dseditgroup -o checkmember -m {{user}} {{admin}}
    ? Create a group
    $ sudo dseditgroup -o create {{team}}
    ? Add a user to a group
    $ sudo dseditgroup -o edit -a {{user}} -t user {{team}}
    ? Remove a user from a group
    $ sudo dseditgroup -o edit -d {{user}} -t user {{team}}

    prog sysadminctl | Add, remove and reset accounts
    use sysadminctl <option> <value>
    tags users create account admin
    sec Check
    ? See whether the guest account is on
    $ sysadminctl -guestAccount status
    ? Check whether a user can unlock FileVault
    $ sysadminctl -secureTokenStatus {{user}}
    ? See the screen lock setting
    $ sysadminctl -screenLock status
    sec Change
    ? Create a user, asking for a password
    $ sudo sysadminctl -addUser {{user}} -fullName "{{Full Name}}" -password -
    ? Reset a password
    $ sudo sysadminctl -resetPasswordFor {{user}} -newPassword -
    ? Delete a user
    $ sudo sysadminctl -deleteUser {{user}}

    prog nvram | Look at the settings the Mac reads when it starts
    use nvram [-p] [name[=value]]
    tags firmware boot variables startup
    sec Read
    ? List every variable
    $ nvram -p
    ? Show the sound volume used at startup
    $ nvram SystemAudioVolume
    ? Show the boot arguments
    $ nvram boot-args
    ? List them as XML
    $ nvram -xp
    sec Change
    ? Turn off the startup chime
    $ sudo nvram StartupMute=%01
    ? Turn it back on
    $ sudo nvram StartupMute=%00

    prog dig | Ask DNS servers what they know about a name
    use dig [@server] <name> [type]
    tags dns lookup domain records nameserver
    sec Everyday
    ? Look up a domain's address
    $ dig {{example.com}}
    ? Print only the answer
    $ dig +short {{example.com}}
    ? Find a domain's mail servers
    $ dig +short {{example.com}} MX
    ? Show its text records, such as SPF
    $ dig +short {{example.com}} TXT
    ? Ask a particular DNS server
    $ dig @1.1.1.1 {{example.com}}
    ? Find the name behind an IP address
    $ dig +short -x {{1.1.1.1}}
    ? Follow the lookup from the root servers down
    $ dig +trace {{example.com}}

    prog nslookup | A simpler way to ask DNS about a name
    use nslookup <name> [server]
    tags dns lookup domain
    sec Everyday
    ? Look up a domain
    $ nslookup {{example.com}}
    ? Ask a particular server
    $ nslookup {{example.com}} 8.8.8.8
    ? Find mail servers
    $ nslookup -type=MX {{example.com}}
    ? Find the name behind an address
    $ nslookup {{1.1.1.1}}

    prog host | The quickest DNS lookup
    use host <name> [server]
    tags dns lookup ip address
    sec Everyday
    ? Find a domain's addresses
    $ host {{example.com}}
    ? Find the name for an address
    $ host {{1.1.1.1}}
    ? Find the mail servers
    $ host -t MX {{example.com}}
    ? Find the name servers
    $ host -t NS {{example.com}}

    prog nc | Test ports, or send data between two machines
    use nc [-lvz] <host> <port>
    tags netcat port scan listen socket
    sec Check ports
    ? See whether a port is open
    $ nc -vz {{host}} {{443}}
    ? Check a range of ports
    $ nc -vz {{localhost}} 8000-8010
    ? Give up after three seconds
    $ nc -vz -G 3 {{host}} {{22}}
    sec Send data
    ? Wait for a message on a port
    $ nc -l {{9000}}
    ? Send a message to it
    $ echo "{{hello}}" | nc {{host}} {{9000}}
    ? Copy a file across the network, receiving side
    $ nc -l {{9000}} > {{file}}

    prog sftp | Browse and copy files on another machine
    use sftp [user@]host
    tags ssh ftp upload download transfer
    sec Connect
    ? Open a session
    $ sftp {{user}}@{{host}}
    ? Connect on a different port
    $ sftp -P {{2222}} {{user}}@{{host}}
    ? Sign in with a particular key
    $ sftp -i {{~/.ssh/id_ed25519}} {{user}}@{{host}}
    sec Copy
    ? Fetch one file without staying connected
    $ sftp {{user}}@{{host}}:{{/path/file}} {{folder}}
    ? Run a list of commands from a file
    $ sftp -b {{commands.txt}} {{user}}@{{host}}

    prog whois | Find out who registered a domain
    use whois <domain | address>
    tags domain owner registrar ip
    sec Everyday
    ? Look up a domain
    $ whois {{example.com}}
    ? See when it expires
    $ whois {{example.com}} | grep -i expir
    ? Find the registrar
    $ whois {{example.com}} | grep -i registrar
    ? Find who owns an IP address
    $ whois {{93.184.215.14}}

    prog nettop | Watch which programs are using the network
    use nettop [-P] [-m tcp]
    tags network usage bandwidth monitor
    sec Everyday
    ? Watch network use live (q quits)
    $ nettop
    ? One line per program
    $ nettop -P
    ? Take one snapshot
    $ nettop -P -l 1
    ? Watch one process
    $ nettop -p {{pid}}
    ? Show only TCP connections
    $ nettop -m tcp

    prog tcpdump | Record and inspect network traffic
    use tcpdump [-i interface] [filter]
    tags packets capture sniff pcap
    sec Capture
    ? List the network interfaces
    $ sudo tcpdump -D
    ? Watch traffic on Wi-Fi
    $ sudo tcpdump -i en0 -n
    ? Only web traffic, first twenty packets
    $ sudo tcpdump -i en0 -n -c 20 port 443
    ? Only traffic to or from one machine
    $ sudo tcpdump -n host {{192.168.1.20}}
    sec Save and read
    ? Save a capture to open in Wireshark
    $ sudo tcpdump -i en0 -w {{capture.pcap}}
    ? Read a saved capture
    $ tcpdump -n -r {{capture.pcap}}

    prog networkQuality | Apple's built-in internet speed test
    use networkQuality [-v]
    tags speed test bandwidth internet
    sec Everyday
    ? Run a speed test
    $ networkQuality
    ? Show more detail
    $ networkQuality -v
    ? Measure download and upload separately
    $ networkQuality -s
    ? Test one interface
    $ networkQuality -I en0
    ? Get the results as JSON
    $ networkQuality -c

    prog ssh-add | Load SSH keys so you do not retype passphrases
    use ssh-add [-l] [key]
    tags ssh agent keys passphrase keychain
    sec Everyday
    ? Load your key
    $ ssh-add {{~/.ssh/id_ed25519}}
    ? Load it and remember the passphrase
    $ ssh-add --apple-use-keychain {{~/.ssh/id_ed25519}}
    ? List the loaded keys
    $ ssh-add -l
    ? Forget the key after an hour
    $ ssh-add -t 1h {{~/.ssh/id_ed25519}}
    ? Remove every key
    $ ssh-add -D

    prog ssh-agent | Run an SSH key agent
    use ssh-agent [-s] [-t life]
    tags ssh keys agent
    sec Everyday
    ? Start an agent for this shell
    $ eval "$(ssh-agent -s)"
    ? Start one that forgets keys after an hour
    $ eval "$(ssh-agent -s -t 1h)"
    ? Stop it
    $ ssh-agent -k
    ? Check whether one is running
    $ echo $SSH_AUTH_SOCK

    prog openssl | Random secrets, hashes, encryption and certificates
    use openssl <command> [options]
    tags encrypt certificate tls ssl random hash
    sec Random and hashes
    ? Make a random password
    $ openssl rand -base64 24
    ? Make a random hex token
    $ openssl rand -hex 32
    ? Print a file's SHA-256
    $ openssl dgst -sha256 {{file}}
    sec Certificates
    ? See when a website's certificate expires
    $ echo | openssl s_client -connect {{example.com}}:443 -servername {{example.com}} 2>/dev/null | openssl x509 -noout -dates
    ? Read a certificate file
    $ openssl x509 -in {{cert.pem}} -noout -text
    ? Make a self-signed certificate for testing
    $ openssl req -x509 -newkey rsa:2048 -nodes -keyout {{key.pem}} -out {{cert.pem}} -days 365
    sec Encrypt
    ? Encrypt a file with a password
    $ openssl enc -aes-256-cbc -salt -pbkdf2 -in {{file}} -out {{file.enc}}
    ? Decrypt it
    $ openssl enc -d -aes-256-cbc -pbkdf2 -in {{file.enc}} -out {{file}}

    prog security | Read and save passwords in the macOS keychain
    use security <command> [options]
    tags keychain password certificate identity signing
    sec Passwords
    ? Save a password in your keychain
    $ security add-generic-password -s {{service}} -a "$USER" -w {{password}}
    ? Read it back
    $ security find-generic-password -s {{service}} -w
    ? Delete it
    $ security delete-generic-password -s {{service}}
    ? Show your Wi-Fi password
    $ security find-generic-password -D "AirPort network password" -a "{{network}}" -w
    sec Certificates
    ? List the identities that can sign code
    $ security find-identity -v -p codesigning
    ? List your keychains
    $ security list-keychains

    prog codesign | Sign Mac apps, or check who signed them
    use codesign [-dv] [-s identity] <app>
    tags signature sign verify notarize
    sec Inspect
    ? See who signed an app
    $ codesign -dv --verbose=4 {{/Applications/Safari.app}}
    ? Check a signature is intact
    $ codesign --verify --deep --strict {{MyApp.app}}
    ? Show an app's entitlements
    $ codesign -d --entitlements - {{MyApp.app}}
    sec Sign
    ? Sign for your own Mac only
    $ codesign --force --deep -s - {{MyApp.app}}
    ? Sign with your developer identity
    $ codesign --force --options runtime --timestamp -s "{{Developer ID Application: Name}}" {{MyApp.app}}

    prog spctl | Check whether macOS will let an app open
    use spctl -a [-v] <app>
    tags gatekeeper security notarized allow
    sec Everyday
    ? See whether Gatekeeper is on
    $ spctl --status
    ? Check whether an app would be allowed to run
    $ spctl -a -v {{/Applications/MyApp.app}}
    ? Check an installer package
    $ spctl -a -v -t install {{installer.pkg}}
    ? See why an app was refused
    $ spctl -a -vv {{MyApp.app}}

    prog csrutil | Check whether macOS system files are protected
    use csrutil status
    tags sip system integrity protection
    sec Everyday
    ? See whether protection is on
    $ csrutil status
    ? Check the sealed system volume
    $ csrutil authenticated-root status
    ? Check the macOS version alongside it
    $ sw_vers --productVersion && csrutil status
    ? Check protection and Gatekeeper together
    $ csrutil status; spctl --status

    prog tccutil | Make macOS ask again for camera, microphone and file access
    use tccutil reset <service> [bundle-id]
    tags privacy tcc camera microphone reset
    sec One app
    ? Ask again before an app uses the camera
    $ tccutil reset Camera {{com.example.app}}
    ? Ask again before it uses the microphone
    $ tccutil reset Microphone {{com.example.app}}
    ? Reset every privacy choice for one app
    $ tccutil reset All {{com.example.app}}
    sec All apps
    ? Ask again about screen recording
    $ tccutil reset ScreenCapture
    ? Reset full disk access
    $ tccutil reset SystemPolicyAllFiles

    prog mount | See what disks are attached, and attach network shares
    use mount [-t type] [-o options] <device> <folder>
    tags disk volume attach filesystem
    sec Look
    ? List everything that is mounted
    $ mount
    ? Show only real disks
    $ mount | grep /dev/disk
    ? List network shares
    $ mount -t smbfs
    sec Attach
    ? Mount a Windows share
    $ mount -t smbfs //{{user}}@{{server}}/{{share}} {{folder}}
    ? Mount a disk read-only
    $ diskutil mount readOnly {{disk2s1}}

    prog umount | Detach a disk or network share
    use umount [-f] <folder>
    tags unmount eject detach disk
    sec Everyday
    ? Detach a disk
    $ umount {{/Volumes/Backup}}
    ? Eject it the friendly way
    $ diskutil eject {{/Volumes/Backup}}
    ? Force a stuck share to disconnect
    $ umount -f {{/Volumes/shared}}
    ? See what is still using a disk
    $ lsof +D {{/Volumes/Backup}}

    prog dd | Copy disks and raw data exactly, byte for byte
    use dd if=<source> of=<destination> [bs=size]
    tags disk image copy raw usb
    sec Disks
    ? Write an image to a USB drive (erases the drive)
    $ sudo dd if={{image.iso}} of=/dev/r{{disk4}} bs=1m status=progress
    ? Back up a whole drive to an image
    $ sudo dd if=/dev/r{{disk4}} of={{backup.img}} bs=1m status=progress
    sec Files
    ? Make a 10 MB file of zeros
    $ dd if=/dev/zero of={{file}} bs=1m count=10
    ? Make a file of random data
    $ dd if=/dev/urandom of={{file}} bs=1m count=1
    ? Measure how fast the disk writes
    $ dd if=/dev/zero of={{testfile}} bs=1m count=1024

    prog fsck_apfs | Check an APFS disk's structure
    use fsck_apfs -n <disk>
    tags disk repair check filesystem
    sec Everyday
    ? Check a disk without changing it
    $ sudo fsck_apfs -n /dev/{{disk2s1}}
    ? Do a quick check
    $ sudo fsck_apfs -q /dev/{{disk2s1}}
    ? Check the startup disk while it is in use
    $ sudo fsck_apfs -n -l /dev/{{disk1s1}}
    ? Let Disk Utility do it instead
    $ diskutil verifyVolume {{disk2s1}}

    prog osascript | Control Mac apps from the command line
    use osascript -e '<script>'
    tags applescript automation apps notification dialog
    sec Notify
    ? Show a notification
    $ osascript -e 'display notification "{{Done}}" with title "{{Terminal}}"'
    ? Show a dialog box
    $ osascript -e 'display dialog "{{Continue?}}"'
    ? Notify when a long job finishes
    $ {{command}} && osascript -e 'display notification "Finished"'
    sec Control apps
    ? Set the volume to 30 percent
    $ osascript -e 'set volume output volume 30'
    ? Quit an app politely
    $ osascript -e 'quit app "{{Safari}}"'
    ? Get the address of the front Safari tab
    $ osascript -e 'tell app "Safari" to get URL of front document'
    ? Toggle dark mode
    $ osascript -e 'tell app "System Events" to tell appearance preferences to set dark mode to not dark mode'

    prog pbpaste | Get the clipboard's contents into the terminal
    use pbpaste [> file]
    tags clipboard paste
    sec Everyday
    ? Print the clipboard
    $ pbpaste
    ? Save it to a file
    $ pbpaste > {{file}}
    ? Add it to the end of a file
    $ pbpaste >> {{file}}
    sec With other commands
    ? Sort the lines on the clipboard
    $ pbpaste | sort | pbcopy
    ? Count the words on the clipboard
    $ pbpaste | wc -w
    ? Strip formatting from the clipboard
    $ pbpaste -Prefer txt | pbcopy
    ? Search the clipboard
    $ pbpaste | grep "{{fox}}"

    prog shortcuts | Run Shortcuts from the terminal and scripts
    use shortcuts run <name>
    tags automation workflow siri
    sec Everyday
    ? List your shortcuts
    $ shortcuts list
    ? Run one
    $ shortcuts run "{{name}}"
    ? Give it a file to work on
    $ shortcuts run "{{name}}" -i {{file}}
    ? Save its result
    $ shortcuts run "{{name}}" -i {{file}} -o {{result}}
    ? Open one to edit
    $ shortcuts view "{{name}}"

    prog qlmanage | Preview files and make thumbnails from the terminal
    use qlmanage -p <file>
    tags quicklook preview thumbnail
    sec Everyday
    ? Preview a file as if you pressed Space in Finder
    $ qlmanage -p {{file}}
    ? Make a PNG thumbnail
    $ qlmanage -t -s 512 -o {{folder}} {{file}}
    ? Reset Quick Look when previews stop working
    $ qlmanage -r
    ? List installed preview plugins
    $ qlmanage -m

    prog mdimport | Make Spotlight index a file again
    use mdimport [-i] <file>
    tags spotlight index search reindex
    sec Everyday
    ? Index a file or folder right now
    $ mdimport {{folder}}
    ? See what Spotlight would extract from a file
    $ mdimport -t -d2 {{file}}
    ? List the installed importers
    $ mdimport -L
    ? See every attribute Spotlight can store
    $ mdimport -A

    prog afplay | Play audio from the terminal
    use afplay <file>
    tags audio sound music alert
    sec Everyday
    ? Play a file
    $ afplay {{song.mp3}}
    ? Play a system sound when a job finishes
    $ {{command}}; afplay /System/Library/Sounds/Glass.aiff
    ? Play quietly
    $ afplay -v 0.3 {{file}}
    ? Play just ten seconds
    $ afplay -t 10 {{file}}
    ? Play at double speed
    $ afplay -r 2 {{file}}

    prog afconvert | Convert between audio formats
    use afconvert -f <format> -d <data> <in> <out>
    tags audio convert m4a wav aac
    sec Everyday
    ? Convert to AAC in an M4A file
    $ afconvert -f m4af -d aac {{input.wav}} {{output.m4a}}
    ? Convert to WAV
    $ afconvert -f WAVE -d LEI16 {{input.m4a}} {{output.wav}}
    ? Set the bit rate
    $ afconvert -f m4af -d aac -b 128000 {{input.wav}} {{output.m4a}}
    ? Turn speech from say into a smaller file
    $ say -o {{speech.aiff}} "{{text}}" && afconvert -f m4af -d aac {{speech.aiff}} {{speech.m4a}}

    prog pkgutil | See what installers put on your Mac
    use pkgutil [--pkgs | --files <id>]
    tags package installer receipt pkg
    sec Installed
    ? List installed packages
    $ pkgutil --pkgs
    ? Find packages by name
    $ pkgutil --pkgs | grep -i {{apple}}
    ? See the files a package installed
    $ pkgutil --files {{com.example.pkg}}
    ? Find which package a file came from
    $ pkgutil --file-info {{/usr/local/bin/tool}}
    sec A downloaded installer
    ? Check who signed it
    $ pkgutil --check-signature {{installer.pkg}}
    ? See what it will install before running it
    $ pkgutil --payload-files {{installer.pkg}}
    ? Unpack it to look at its scripts
    $ pkgutil --expand {{installer.pkg}} {{folder}}

    prog installer | Run a Mac installer without clicking through it
    use installer -pkg <file> -target /
    tags install package pkg
    sec Everyday
    ? Install a package
    $ sudo installer -pkg {{installer.pkg}} -target /
    ? Watch what it is doing
    $ sudo installer -verbose -pkg {{installer.pkg}} -target /
    ? See what a package is before installing
    $ installer -pkginfo -pkg {{installer.pkg}}
    ? Check its signature first
    $ pkgutil --check-signature {{installer.pkg}}

    prog xcode-select | Install the command line developer tools
    use xcode-select [--install | -p]
    tags xcode developer tools git clang install
    sec Everyday
    ? Install git, clang and make
    $ xcode-select --install
    ? See which Xcode is active
    $ xcode-select -p
    ? Switch to a particular Xcode
    $ sudo xcode-select -s {{/Applications/Xcode.app}}
    ? Fix a broken setting
    $ sudo xcode-select --reset

    prog xcrun | Find and run developer tools, including the Simulator's
    use xcrun <tool> [arguments]
    tags xcode simulator simctl tools
    sec Find
    ? Find where a tool is
    $ xcrun --find {{clang}}
    ? Show the iOS Simulator SDK's location
    $ xcrun --sdk iphonesimulator --show-sdk-path
    sec Simulator
    ? List simulators
    $ xcrun simctl list devices
    ? Boot one
    $ xcrun simctl boot "{{iPhone 17 Pro}}"
    ? Take a screenshot of it
    $ xcrun simctl io booted screenshot {{shot.png}}
    ? Open a link in it
    $ xcrun simctl openurl booted {{https://example.com}}

    prog xcodebuild | Build and test Xcode projects without opening Xcode
    use xcodebuild -scheme <name> [action]
    tags xcode build test ios mac app
    sec Look
    ? List a project's schemes
    $ xcodebuild -list
    ? Show the Xcode version
    $ xcodebuild -version
    ? List the SDKs
    $ xcodebuild -showsdks
    sec Build
    ? Build a scheme
    $ xcodebuild -scheme {{MyApp}} build
    ? Run the tests on a simulator
    $ xcodebuild test -scheme {{MyApp}} -destination 'platform=iOS Simulator,name={{iPhone 17 Pro}}'
    ? Remove old build products
    $ xcodebuild -scheme {{MyApp}} clean

    prog clang | Apple's C compiler
    use clang [options] <file> ... -o <name>
    tags compiler gcc c cpp build
    sec Compile
    ? Compile and run a C program
    $ clang {{main.c}} -o {{program}} && ./{{program}}
    ? Turn on warnings
    $ clang -Wall -Wextra {{main.c}} -o {{program}}
    ? Build for debugging
    $ clang -g -O0 {{main.c}} -o {{program}}
    ? Catch memory errors while it runs
    $ clang -g -fsanitize=address {{main.c}} -o {{program}}
    ? Build a universal app for both processors
    $ clang -arch arm64 -arch x86_64 {{main.c}} -o {{program}}

    prog lldb | Pause a program and look inside it
    use lldb <program>
    tags debugger breakpoint crash backtrace
    sec Start
    ? Debug a program
    $ lldb ./{{program}}
    ? Pass the program its arguments
    $ lldb -- ./{{program}} {{argument}}
    ? Attach to something already running
    $ lldb -p {{pid}}
    sec In one go
    ? Run it and show where it crashed
    $ lldb -b -o run -o bt ./{{program}}
    ? Open a crash dump
    $ lldb -c {{core}} ./{{program}}

    prog python3 | Run Python scripts, and use its handy built-in tools
    use python3 [script | -c code | -m module]
    tags python script interpreter server json
    sec Run
    ? Run a script
    $ python3 {{script.py}}
    ? Run one line
    $ python3 -c 'print({{2**10}})'
    ? Show the version
    $ python3 --version
    sec Built-in tools
    ? Serve this folder as a website
    $ python3 -m http.server {{8000}}
    ? Make a virtual environment
    $ python3 -m venv .venv && source .venv/bin/activate
    ? Tidy up some JSON
    $ curl -s {{url}} | python3 -m json.tool
    ? Install a package for this project
    $ python3 -m pip install {{package}}

    prog perl | One-line text editing with powerful patterns
    use perl [-pe code] [file]
    tags script regex replace text
    sec Edit text
    ? Replace text, printing the result
    $ perl -pe 's/{{old}}/{{new}}/g' {{file}}
    ? Replace inside the file itself, keeping a backup
    $ perl -i.bak -pe 's/{{old}}/{{new}}/g' {{file}}
    ? Print only matching lines
    $ perl -ne 'print if /{{pattern}}/' {{file}}
    sec Calculate
    ? Add up the first column
    $ perl -lane '$s += $F[0]; END { print $s }' {{file}}
    ? Show the version
    $ perl -v

    prog sqlite3 | Query a SQLite database file
    use sqlite3 <database> [sql]
    tags database sql query
    sec Look
    ? List the tables
    $ sqlite3 {{app.db}} ".tables"
    ? Show how a table is laid out
    $ sqlite3 {{app.db}} ".schema {{users}}"
    ? Show rows with headings
    $ sqlite3 -header -column {{app.db}} "SELECT * FROM {{users}} LIMIT 10"
    sec Move data
    ? Export a table as CSV
    $ sqlite3 -header -csv {{app.db}} "SELECT * FROM {{users}}" > {{users.csv}}
    ? Import a CSV file
    $ sqlite3 {{app.db}} ".import --csv {{users.csv}} {{users}}"
    ? Back up a database
    $ sqlite3 {{app.db}} ".backup {{backup.db}}"

    prog crontab | Run commands on a timetable
    use crontab [-l | -e]
    tags cron schedule timer repeat daily
    sec Manage
    ? Show your schedule
    $ crontab -l
    ? Edit it
    $ crontab -e
    ? Back it up
    $ crontab -l > {{crontab.txt}}
    ? Restore it
    $ crontab {{crontab.txt}}
    sec Add a job without an editor
    ? Run something every day at 9am
    $ (crontab -l; echo "0 9 * * * {{command}}") | crontab -
    ? Run something every five minutes
    $ (crontab -l; echo "*/5 * * * * {{command}}") | crontab -

    prog at | Queue a command to run at a certain time
    use at <time>
    tags schedule later once delay
    sec Everyday
    ? Run a command in an hour
    $ echo "{{command}}" | at now + 1 hour
    ? Run it at 9pm
    $ echo "{{command}}" | at 21:00
    ? List waiting jobs
    $ atq
    ? Cancel a job
    $ atrm {{1}}
    ? Turn the scheduler on, which macOS leaves off
    $ sudo launchctl load -w /System/Library/LaunchDaemons/com.apple.atrun.plist

    prog man | Read the built-in manual (q quits)
    use man [section] <command>
    tags manual help documentation
    sec Everyday
    ? Read about a command
    $ man {{ls}}
    ? Search for commands about a subject
    $ man -k {{compress}}
    ? Get a one-line description
    $ man -f {{ls}}
    ? Open section 5, which covers file formats
    $ man 5 {{crontab}}
    ? Save a manual as plain text
    $ man {{ls}} | col -b > {{ls.txt}}

    prog apropos | Find a command when you do not know its name
    use apropos <word>
    tags search manual find command help
    sec Everyday
    ? Find commands about a subject
    $ apropos {{password}}
    ? Search for several words
    $ apropos {{disk}} {{image}}
    ? Show only user commands
    $ apropos {{network}} | grep '(1)'
    ? Then read the one you want
    $ man {{networksetup}}

    prog cd | Move between folders
    use cd [folder]
    tags change directory navigate folder zsh builtin
    sec Everyday
    ? Go to a folder
    $ cd {{folder}}
    ? Go home
    $ cd
    ? Go up one level
    $ cd ..
    ? Go back to where you just were
    $ cd -
    ? Make a folder and go into it
    $ mkdir -p {{folder}} && cd {{folder}}
    ? Go to a script's own folder
    $ cd "$(dirname "$0")"

    prog pwd | Show which folder you are in
    use pwd [-LP]
    tags current folder path working directory zsh builtin
    sec Everyday
    ? Print the current folder
    $ pwd
    ? Print the real path, with links resolved
    $ pwd -P
    ? Copy it to the clipboard
    $ pwd | pbcopy
    ? Remember it in a variable
    $ here=$(pwd)

    prog alias | Make shortcuts for commands you type a lot
    use alias name='command'
    tags shortcut abbreviation zsh builtin
    sec Everyday
    ? List your aliases
    $ alias
    ? Make a shortcut
    $ alias {{ll}}='ls -lah'
    ? Keep it for every new window
    $ echo "alias {{ll}}='ls -lah'" >> ~/.zshrc
    ? See what one stands for
    $ alias {{ll}}
    sec zsh extras
    ? A global alias that works in the middle of a line
    $ alias -g {{G}}='| grep'
    ? Open any .txt file by typing its name
    $ alias -s txt='open -e'
    ? Remove an alias
    $ unalias {{ll}}

    prog unalias | Remove a shortcut
    use unalias <name>
    tags remove alias zsh builtin
    sec Everyday
    ? Remove one alias
    $ unalias {{ll}}
    ? Remove every alias in this window
    $ unalias -a
    ? Remove those matching a pattern
    $ unalias -m '{{g*}}'
    ? Run a command ignoring its alias, without removing it
    $ \{{ls}}

    prog export | Set environment variables
    use export NAME=value
    tags environment variable path set zsh builtin
    sec Everyday
    ? Set a variable for this window
    $ export {{NAME}}="{{value}}"
    ? Add a folder to your PATH
    $ export PATH="{{$HOME/bin}}:$PATH"
    ? Keep it for every new window
    $ echo 'export {{NAME}}="{{value}}"' >> ~/.zshrc
    ? Choose your editor
    $ export EDITOR={{vim}}
    ? List exported variables
    $ export -p

    prog unset | Remove a variable or function
    use unset <name>
    tags remove variable environment zsh builtin
    sec Everyday
    ? Delete a variable
    $ unset {{NAME}}
    ? Delete a function
    $ unset -f {{name}}
    ? Delete everything matching a pattern
    $ unset -m '{{TEMP_*}}'
    ? Check it has gone
    $ echo ${{NAME}}

    prog set | Switch shell behaviour on and off, mostly in scripts
    use set [-eux] [-o option]
    tags options strict script debug zsh builtin
    sec In scripts
    ? Stop on any error, including unset variables
    $ set -euo pipefail
    ? Show each command as it runs
    $ set -x
    ? Stop showing them
    $ set +x
    ? Set the arguments a script sees
    $ set -- {{one}} {{two}}
    sec Look
    ? List every variable and its value
    $ set
    ? Show which options are on
    $ set -o

    prog setopt | Turn on zsh features
    use setopt <option> ...
    tags options zsh zshrc history glob builtin
    sec Handy options
    ? Type a folder name to go into it
    $ setopt auto_cd
    ? Share history between all open windows
    $ setopt share_history
    ? Do not save the same command twice in a row
    $ setopt hist_ignore_dups
    ? Let patterns match nothing without an error
    $ setopt null_glob
    ? Offer to correct mistyped commands
    $ setopt correct
    ? Turn on extra pattern matching
    $ setopt extended_glob
    sec Check
    ? Show the options you have changed
    $ setopt
    ? Turn one back off
    $ unsetopt {{correct}}

    prog source | Load a script's settings into the shell you are using
    use source <file>
    tags load reload zshrc dot script zsh builtin
    sec Everyday
    ? Reload your settings after editing them
    $ source ~/.zshrc
    ? Switch into a Python virtual environment
    $ source {{.venv}}/bin/activate
    ? Load variables from a file
    $ source {{env.sh}}
    ? Load every variable from a .env file
    $ set -a; source .env; set +a

    prog history | Find and reuse earlier commands
    use history [-di] [start]
    tags past commands recall search zsh builtin
    sec Look
    ? Show recent commands
    $ history
    ? Show the last fifty
    $ history -50
    ? Show everything
    $ history 1
    ? Show when each was run
    $ history -i
    sec Reuse
    ? Search for a command you ran before
    $ history 1 | grep "{{git}}"
    ? Run the last command again
    $ !!
    ? Run command number 42 again
    $ !{{42}}
    ? See your most used commands
    $ history 1 | awk '{print $2}' | sort | uniq -c | sort -rn | head

    prog type | Find out whether a name is a program, alias or built in
    use type [-a] <name>
    tags which what is command lookup zsh builtin
    sec Everyday
    ? See what a command really is
    $ type {{ls}}
    ? Show every version on your Mac
    $ type -a {{python3}}
    ? Just say what kind of thing it is
    $ type -w {{cd}}
    ? Show the body of a function
    $ type -f {{name}}

    prog whence | zsh's own way of looking up commands
    use whence [-av] <name>
    tags lookup which type zsh builtin
    sec Everyday
    ? Find where a command lives
    $ whence {{git}}
    ? Describe it
    $ whence -v {{cd}}
    ? Show every match
    $ whence -a {{python3}}
    ? Find every command matching a pattern
    $ whence -m '{{git*}}'

    prog read | Ask the user a question in a script
    use read [-rs] "name?prompt"
    tags input prompt ask script zsh builtin
    sec Ask
    ? Ask for a value
    $ read "{{name}}?{{Your name: }}"
    ? Ask for a password without showing it
    $ read -s "{{pass}}?Password: "
    ? Ask yes or no
    $ read -q "?Continue? [y/n] " && {{command}}
    ? Wait ten seconds for an answer
    $ read -t 10 {{answer}}
    sec Loops
    ? Go through a file line by line
    $ while IFS= read -r line; do echo "$line"; done < {{file}}

    prog test | Check files and values in scripts
    use test <expression>
    tags if condition check exists zsh builtin
    sec Files
    ? Run something only if a file exists
    $ test -f {{file}} && {{command}}
    ? Make a folder only if it is missing
    $ test -d {{folder}} || mkdir {{folder}}
    ? Check a file is not empty
    $ [[ -s {{file}} ]] && echo "has content"
    sec Values
    ? Check a variable is set
    $ [[ -n "${{NAME}}" ]] && echo set
    ? Compare two numbers
    $ (( {{5}} > {{3}} )) && echo bigger
    ? Match text against a pattern
    $ [[ {{name}} == *.txt ]] && echo "a text file"

    prog jobs | See what is running in the background of this window
    use jobs [-l]
    tags background job control suspended zsh builtin
    sec Everyday
    ? List background jobs
    $ jobs
    ? Include their process IDs
    $ jobs -l
    ? Start something in the background
    $ {{command}} &
    ? Bring job 1 to the front
    $ fg %1
    ? Stop job 1
    $ kill %1

    prog fg | Return to a paused or background job
    use fg [%job]
    tags foreground resume job zsh builtin
    sec Everyday
    ? Resume the job you paused with Control-Z
    $ fg
    ? Resume a particular job
    $ fg %{{2}}
    ? Resume the most recent vim
    $ fg %vim
    ? See the job numbers first
    $ jobs

    prog bg | Keep a paused job running while you do something else
    use bg [%job]
    tags background resume job zsh builtin
    sec Everyday
    ? Press Control-Z to pause, then carry on in the background
    $ bg
    ? Carry on a particular job
    $ bg %{{1}}
    ? Check that it is running
    $ jobs
    ? Bring it back later
    $ fg %{{1}}

    prog disown | Let a background job outlive the window
    use disown [%job]
    tags detach background keep running zsh builtin
    sec Everyday
    ? Detach the current job
    $ disown
    ? Detach a particular job
    $ disown %{{1}}
    ? Start something and detach it at once
    $ {{command}} &!
    ? Start it so closing the window cannot stop it
    $ nohup {{command}} & disown

    prog wait | Pause until background work is done
    use wait [job]
    tags background finish parallel zsh builtin
    sec Everyday
    ? Wait for every background job
    $ wait
    ? Wait for one job
    $ wait %{{1}}
    ? Run two things at once, then carry on
    $ {{first}} & {{second}} & wait
    ? Get the result of a background command
    $ {{command}} & wait $!; echo $?

    prog trap | Clean up when a script ends or is interrupted
    use trap '<command>' <signal> ...
    tags signal cleanup exit interrupt script zsh builtin
    sec In scripts
    ? Delete a temporary file when the script ends
    $ trap 'rm -f "{{$tmp}}"' EXIT
    ? Say something when Control-C is pressed
    $ trap 'echo Interrupted; exit 1' INT
    ? Ignore Control-C
    $ trap '' INT
    ? Restore the normal behaviour
    $ trap - INT
    ? Show the traps that are set
    $ trap

    prog pushd | Jump to a folder and keep a way back
    use pushd <folder>
    tags directory stack navigate zsh builtin
    sec Everyday
    ? Go somewhere, saving where you are
    $ pushd {{folder}}
    ? Come back
    $ popd
    ? Swap between the last two folders
    $ pushd
    ? See the saved folders
    $ dirs -v
    ? Visit a folder, run something, come back
    $ pushd {{folder}} && {{command}}; popd

    prog popd | Return to where pushd came from
    use popd
    tags directory stack back zsh builtin
    sec Everyday
    ? Go back to the previous folder
    $ popd
    ? Go back without printing anything
    $ popd -q
    ? Drop a saved folder without moving
    $ popd +{{1}}
    ? Save a folder first
    $ pushd {{folder}}

    prog dirs | See the folders pushd has saved
    use dirs [-v]
    tags directory stack list zsh builtin
    sec Everyday
    ? Show the saved folders
    $ dirs
    ? Number them
    $ dirs -v
    ? Jump to number 2
    $ cd ~{{2}}
    ? Forget them all
    $ dirs -c

    """#
}
