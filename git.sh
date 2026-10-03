function gs() {
    git -c color.status=always status | less -R
    git status | head -1 | cut -d ' ' -f 3
}
function gd() { git diff --color=always "$@" | less -R; }
function gl() {
    git log --color=always "$@" | less -R
}

function ga() {
    if [ -z "$1" ]; then 
        git add .
    else
        git add "$@"
    fi
}

alias 'gc=git commit -m'
alias 'gc.empty=git commit --allow-empty -m "Empty commit to trigger build"'
alias 'gsl=git stash list'
alias 'git.conflicts=git diff --name-only --diff-filter=U | less'
alias 'git.search.deleted.file=git rev-list -n 1 HEAD --'

function gb.grep.all() {
    gb --all | grep -i $1 | less
}

function gb.grep() {
    gb | grep -i $1 | less
}

# git push with checking for master branch
function gp() {
    # checking if it's on master branch
    CHECK=$(git status | head -1 | grep 'On branch master')
    if [ -n "$CHECK" ]; then
        read -p 'Type "no" to stop commiting to master branch:' CONFIRMATION
        if [ "$CONFIRMATION" == "no" ]; then
            echo 'You are safe. Nothing was deleted.'
        else
            git push
        fi
    else
        git push
    fi
    unset CHECK
}

function gb() { git branch "$@" | less; }

# view and delete branches
function gb.delete() {
    FILE=/tmp/git.branch
    if [ "$1" == "force" ]; then
        MODE='-D'
    else
        MODE='-d'
    fi
    git branch | grep -v '\*' > $FILE
    vim $FILE
    echo You are about to delete the following branches
    echo -------------------------
    cat $FILE
    echo -------------------------
    read -p 'Type "yes" to confirm to delete branches: ' CONFIRMATION
    if [ "$CONFIRMATION" == "yes" ]; then
        cat $FILE | xargs git branch $MODE | less
        rm $FILE
    else
        echo 'You are safe. Nothing was deleted.'
    fi
    unset FILE
    unset CONFIRMATION
    unset MODE
}

# view and delete branches with force
function gb.delete.force() {
    gb.delete 'force'
}

alias git.commit.rollback='git reset --soft HEAD~1'

# This shows diff for one particular commit
git.commit.show() {
    git.from.commit.to.commit $1 $1
}

# This shows all diff pages from the commit value provided
git.from.commit() {
    if [ "$1" == "" ]
    then
        read -p "Enter the first commit: " commit
    else
        commit=$1
    fi

    # clear /tmp/git.diff file
    # filter commit numers from git log
    # use awk to print until it reaches the specific commit number
    # reverse the order
    # for each commit number, write `git show` to /tmp/git.diff file
    # use less to view the result
    echo '' > /tmp/git.diff | \
        git log | \
        sed -n 's/^commit \([^}]*\)/\1/p' | \
        awk "BEGIN{a=0}{if(a==0){print}; if(/^$commit/){a=1}}" | \
        breverse | \
        while read x; do git show $x --color=always >> /tmp/git.diff; done && \
            less -R /tmp/git.diff
    unset commit
}

# This shows all diff pages from commit #1 to commit #2
git.from.commit.to.commit() {
    if [ "$1" == "" ]
    then
        read -p "Enter the first commit: " commit1
    else
        commit1=$1
    fi


    if [ "$2" == "" ]
    then
        read -p "Enter the last commit: " commit2
    else
        commit2=$2
    fi

    # clear /tmp/git.diff file
    # filter commit numers from git log
    # use awk to print until it reaches the specific commit number
    # reverse the order
    # for each commit number, write `git show` to /tmp/git.diff file
    # use less to view the result
    echo '' > /tmp/git.diff | \
        git log | \
        sed -n 's/^commit \([^}]*\)/\1/p' | \
        awk "BEGIN{a=0}{if(/^$commit2/){a=1} if(a==1){print} if(/^$commit1/){a=0}}" | \
        breverse | \
        while read x; do git show $x --color=always >> /tmp/git.diff; done && \
            less -R /tmp/git.diff
    unset commit1
    unset commit2
}


function git.stash.all() {
    git stash save -u "$1"
}

if [ -f ~/.git-completion.bash ]; then
    . ~/.git-completion.bash
fi

function gp.force() {
    TMP_command=$(gp 2>&1 | tail -5 | sed -e 's/^[[:space:]]*//' | head -1)
    eval $TMP_command
    unset TMP_command
}

function git.pr.create() {
    local repo_url base_url username_and_repo branch pr_url
    repo_url=$(git config --get remote.origin.url)

    if [[ "$repo_url" == *"github.com"* ]]; then
        base_url="https://github.com"
        username_and_repo="${repo_url#*github.com/}"
    elif [[ "$repo_url" == *"github.source.internal.cba"* ]]; then
        base_url="https://github.source.internal.cba"
        if [[ "$repo_url" == git@* ]]; then
            username_and_repo="${repo_url#*:}"
        else
            username_and_repo="${repo_url#*github.source.internal.cba/}"
        fi
    else
        echo "Unsupported repository URL: $repo_url"
        return 1
    fi

    username_and_repo="${username_and_repo%.git}"
    branch=$(git rev-parse --abbrev-ref HEAD)
    pr_url="$base_url/$username_and_repo/pull/new/$branch"
    open "$pr_url"
}

function git.rebase.from.upstream.develop() {
    git rebase upstream/develop
}

function git.pr() {
    local TMP_PR="$1"
    local TMP_BRANCHNAME="pr-$TMP_PR"

    if [ "$TMP_PR" != "" ]; then
        echo -n "This will force deletion of branch $TMP_BRANCHNAME [y/n/enter=y]? "
        read TMP_ANSWER
        if [ "$TMP_ANSWER" != "n" ]; then
            git checkout master || git checkout develop
            git branch -D $TMP_BRANCHNAME
            git fetch origin pull/$TMP_PR/head:$TMP_BRANCHNAME
            git checkout $TMP_BRANCHNAME
            ga && gc "DON'T COMMIT"
        else
            echo You cancelled
        fi
    else
        echo Please enter PR number
    fi
}

function git.add.from.status() {
    local TMP_STATUS='/tmp/tmp.git.status'
    local TMP_STATUS1="$TMP_STATUS.1"
    rm -f $TMP_STATUS $TMP_STATUS1
    git status 2>&1 >> $TMP_STATUS
    tail +4 $TMP_STATUS > $TMP_STATUS1
    nvim $TMP_STATUS1
    cat $TMP_STATUS1 | awk -F ':' '{if($2 !="") print $2; else print $1;}' > $TMP_STATUS
    cat $TMP_STATUS | sed '/^$/d' > $TMP_STATUS1
    cat $TMP_STATUS1 | while read TMP_LINE; do
        git add $TMP_LINE
    done
    rm -f $TMP_STATUS $TMP_STATUS1
}

function git.checkout.pull.come.back() {
    local TMP_CURR
    TMP_CURR=$(git status | head -1 | cut -d ' ' -f 3)
    git checkout $1
    git pull
    git checkout $TMP_CURR
}

function git.diff.generate.revert.changes() {
    local TMP_FILE=/tmp/git.revert.commit
    git diff HEAD HEAD^ > $TMP_FILE
    git apply $TMP_FILE
}

function git.bash.commit() {
    local dir="${BASH_DIR:-$HOME/bash}"
    git --git-dir="$dir/.git/" --work-tree="$dir/" add .
    git --git-dir="$dir/.git/" --work-tree="$dir/" commit -m 'new commit'
}

function git.cb.commit() {
    local dir="${CUSTOM_BASH_DIR:-$HOME/custom_bash}"
    git --git-dir="$dir/.git/" --work-tree="$dir/" add .
    git --git-dir="$dir/.git/" --work-tree="$dir/" commit -m 'new commit'
}

function git.log.a.file() {
    git log --all --full-history -- "**/$1"
}

function git.submodule.update() {
    if [ ! -f .gitmodules ]; then
        echo "No .gitmodules found in current directory"
        return 1
    fi

    local TMP_IS_FRESH=true
    local TMP_SUBMODULES=( $(git submodule foreach --quiet 'echo $name') )

    if [ ${#TMP_SUBMODULES[@]} -eq 0 ]; then
        echo "No submodules found"
        return 1
    fi

    local TMP_SUB TMP_SUB_PATH
    for TMP_SUB in "${TMP_SUBMODULES[@]}"; do
        TMP_SUB_PATH=$(git config -f .gitmodules submodule.$TMP_SUB.path)
        if [ -n "$(ls -A "$TMP_SUB_PATH" 2>/dev/null)" ]; then
            TMP_IS_FRESH=false
            break
        fi
    done

    if [ "$TMP_IS_FRESH" = true ]; then
        echo "Fresh checkout detected — submodule directories are empty."
        echo -n "Initialise and update all submodules to latest main? [y/n/enter=y]: "
        read TMP_ANSWER
        if [ "$TMP_ANSWER" != "n" ]; then
            git submodule update --init --recursive
            git submodule foreach 'git checkout main 2>/dev/null || git checkout master 2>/dev/null; git pull'
            echo "All submodules initialised and updated."
        else
            echo "Skipped."
        fi
        return 0
    fi

    echo "Checking submodule branches..."
    local TMP_HAS_FEATURE=false TMP_SUB_BRANCH TMP_SUB_DEFAULT TMP_AHEAD TMP_BEHIND TMP_SUB_DIRTY TMP_ANSWER TMP_MSG

    for TMP_SUB in "${TMP_SUBMODULES[@]}"; do
        TMP_SUB_PATH=$(git config -f .gitmodules submodule.$TMP_SUB.path)
        TMP_SUB_BRANCH=$(git -C "$TMP_SUB_PATH" rev-parse --abbrev-ref HEAD 2>/dev/null)
        TMP_SUB_DEFAULT="main"
        git -C "$TMP_SUB_PATH" show-ref --verify --quiet refs/heads/main 2>/dev/null || TMP_SUB_DEFAULT="master"

        if [ "$TMP_SUB_BRANCH" == "HEAD" ]; then
            TMP_AHEAD=$(git -C "$TMP_SUB_PATH" rev-list HEAD..origin/$TMP_SUB_DEFAULT --count 2>/dev/null)
            TMP_BEHIND=$(git -C "$TMP_SUB_PATH" rev-list origin/$TMP_SUB_DEFAULT..HEAD --count 2>/dev/null)
            if [ "$TMP_AHEAD" == "0" ] && [ "$TMP_BEHIND" == "0" ]; then
                echo " [$TMP_SUB] detached HEAD, up to date with $TMP_SUB_DEFAULT — ok"
            elif [ "$TMP_BEHIND" == "0" ]; then
                TMP_HAS_FEATURE=true
                echo ""
                echo " [$TMP_SUB] detached HEAD — ${TMP_AHEAD} commit(s) behind origin/$TMP_SUB_DEFAULT, nothing unique in HEAD"
                echo -n " Checkout $TMP_SUB_DEFAULT and pull? [y/n/enter=n]: "
                read TMP_ANSWER
                if [ "$TMP_ANSWER" == "y" ]; then
                    git -C "$TMP_SUB_PATH" checkout "$TMP_SUB_DEFAULT"
                    git -C "$TMP_SUB_PATH" pull
                    echo " [$TMP_SUB] switched to $TMP_SUB_DEFAULT and pulled."
                else
                    echo " [$TMP_SUB] left as-is."
                fi
            else
                TMP_HAS_FEATURE=true
                echo ""
                echo " [$TMP_SUB] detached HEAD — ${TMP_BEHIND} unique commit(s) in HEAD not in origin/$TMP_SUB_DEFAULT, ${TMP_AHEAD} commit(s) behind"
                echo -n " View diff in nvim? [y/n/enter=n]: "
                read TMP_ANSWER
                if [ "$TMP_ANSWER" == "y" ]; then
                    git -C "$TMP_SUB_PATH" diff origin/$TMP_SUB_DEFAULT..HEAD | nvim -
                fi
                echo -n " Checkout $TMP_SUB_DEFAULT and pull, or leave as-is? [checkout/leave/enter=leave]: "
                read TMP_ANSWER
                if [ "$TMP_ANSWER" == "checkout" ]; then
                    git -C "$TMP_SUB_PATH" checkout "$TMP_SUB_DEFAULT"
                    git -C "$TMP_SUB_PATH" pull
                    echo " [$TMP_SUB] switched to $TMP_SUB_DEFAULT and pulled."
                else
                    echo " [$TMP_SUB] left as-is."
                fi
            fi
            continue
        fi

        if [ "$TMP_SUB_BRANCH" != "$TMP_SUB_DEFAULT" ]; then
            TMP_HAS_FEATURE=true
            TMP_SUB_DIRTY=$(git -C "$TMP_SUB_PATH" status --porcelain)
            echo ""
            echo " [$TMP_SUB] is on branch '$TMP_SUB_BRANCH' (not $TMP_SUB_DEFAULT)"
            if [ -n "$TMP_SUB_DIRTY" ]; then
                echo " Uncommitted changes detected:"
                git -C "$TMP_SUB_PATH" status --short
                echo ""
                echo -n " Commit and return to $TMP_SUB_DEFAULT, or leave? [commit/leave/enter=leave]: "
                read TMP_ANSWER
                if [ "$TMP_ANSWER" == "commit" ]; then
                    echo -n " Commit message: "
                    read TMP_MSG
                    git -C "$TMP_SUB_PATH" add .
                    git -C "$TMP_SUB_PATH" commit -m "$TMP_MSG"
                    git -C "$TMP_SUB_PATH" checkout "$TMP_SUB_DEFAULT"
                    git -C "$TMP_SUB_PATH" pull
                    echo " [$TMP_SUB] committed, switched to $TMP_SUB_DEFAULT, and pulled."
                else
                    echo " [$TMP_SUB] left as-is on '$TMP_SUB_BRANCH'."
                fi
            else
                echo " No uncommitted changes."
                echo -n " Switch back to $TMP_SUB_DEFAULT and pull? [y/n/enter=n]: "
                read TMP_ANSWER
                if [ "$TMP_ANSWER" == "y" ]; then
                    git -C "$TMP_SUB_PATH" checkout "$TMP_SUB_DEFAULT"
                    git -C "$TMP_SUB_PATH" pull
                    echo " [$TMP_SUB] switched to $TMP_SUB_DEFAULT and pulled."
                else
                    echo " [$TMP_SUB] left as-is on '$TMP_SUB_BRANCH'."
                fi
            fi
        fi
    done

    if [ "$TMP_HAS_FEATURE" = false ]; then
        echo "All submodules are on their default branch."
        echo -n "Pull latest for all submodules? [y/n/enter=y]: "
        read TMP_ANSWER
        if [ "$TMP_ANSWER" != "n" ]; then
            git submodule foreach 'git pull'
            echo "All submodules updated."
        else
            echo "Skipped."
        fi
    fi
}

function git.diff.by.user.from.beginning() {
    local author="$1"
    local ARRAY_FILE="$HOME/Dev/tmp/git.show.diff.by.user"

    if [ -z "$author" ]; then
        echo "Usage: git.diff.by.user.from.beginning \"Author Name or Email\""
        return 1
    fi

    mkdir -p "$HOME/Dev/tmp"

    if [ ! -f "$ARRAY_FILE" ]; then
        echo "Generating commit list for author: $author"
        local commits=( $(git log --author="$author" --pretty=format:"%H" --reverse) )
        echo "commits=(${commits[@]})" > "$ARRAY_FILE"
    else
        echo "Commit array file exists at $ARRAY_FILE."
        read -p "Start from beginning (b) or continue (c)? [b/c]: " choice
        if [ "$choice" = "b" ]; then
            echo "Regenerating commit list for author: $author"
            local commits=( $(git log --author="$author" --pretty=format:"%H" --reverse) )
            echo "commits=(${commits[@]})" > "$ARRAY_FILE"
        fi
    fi

    source "$ARRAY_FILE"

    for commit in "${commits[@]}"; do
        echo "Checking commit $commit"
        git show "$commit"
        read -p "Press Enter to continue, or Ctrl+C to stop..."
    done
}
