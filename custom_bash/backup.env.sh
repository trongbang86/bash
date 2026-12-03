# Copy this to ~/custom_bash/backup.env.sh and edit for your machine.
# Loaded by abp.backup (defined in ~/bash/.bash_profile).
#
# Usage:
# abp.backup # loads ~/bash/backup.sh + this file
# backup # run the backup
# backup.unzip /path/to/backup_YYYYMMDD.zip # restore on a new machine

TMP_BACKUP="$HOME/Dev/tmp/backup1"
BACKUP_DESTINATION="$HOME/Library/CloudStorage/OneDrive-YourOrg"

FILES_TO_BACKUP=(
 "$HOME/.ssh"
 "$HOME/.aws"
 "$HOME/.config/nvim"
 "$HOME/bash"
 "$HOME/custom_bash"
 "$HOME/.copilot/copilot-instructions.md"
 # Prefix a path with * to flatten it (path separators become dashes):
 # "*/path/to/project/.local.env"
)
