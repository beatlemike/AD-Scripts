#!/bin/zsh --no-rcs

####################################################################################################
#
# AD Maintenance
#
####################################################################################################
#
# Description
#
#   Uses swiftDialog to let a user rebind, unbind or bind a Mac computer to Active Directory
#
####################################################################################################
#
# HISTORY
#
#   Version 1.0.0, 12.17.2026, Mike Fredette (@beatlemike)
#
####################################################################################################

####################################################################################################
#
# Global Variables
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Jamf Parameters
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

expected_domain="${4:-"ad.example.com"}"    # Parameter 4: AD domain the computer should be bound to
bind_trigger="${5:-"bind"}"             # Parameter 5: Custom event trigger for the Jamf bind policy

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Variable Types
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Domain the computer is currently bound to (blank if not bound)
ad_domain=$(/usr/sbin/dsconfigad -show | /usr/bin/awk '/Active Directory Domain/ { print $5 }')

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# swiftDialog
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

dialog_bin="/usr/local/bin/dialog"
dialog_command_file="/var/tmp/ad_maintenance_dialog.log"
dialog_title="AD Maintenance"
dialog_icon="SF=person.badge.key.fill,colour=#000080"
dialog_banner_colour="#000080"
dialog_title_colour="#FFFFFF"

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# User
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Get the logged in user and their home folder
logged_in_user=$(/usr/bin/stat -f %Su /dev/console)
user_home=$(/usr/bin/dscl . -read "/Users/$logged_in_user" NFSHomeDirectory | /usr/bin/awk '{print $2}')

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Use the user's Logs folder if someone's logged in, otherwise the system Logs folder
if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
	log_dir="/Library/Logs/ORG"
else
	log_dir="$user_home/Library/Logs/ORG"
fi
log_name="AD Maintenance $(/bin/date "+%Y-%m-%d %H.%M.%S").log"
logfile="$log_dir/$log_name"

####################################################################################################
#
# Functions
#
####################################################################################################

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Logging
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Logs a timestamped message to terminal
logMe() {
	local msg="$1"
	local notimestamp="$2"

	if [[ -z "$msg" || -n "$notimestamp" ]]; then
		echo "$msg"
		[[ -n "$logfile" ]] && echo "$msg" >> "$logfile"
		return
	fi

	local ts
	ts=$(date "+%b %e %T")

	echo "$ts $msg"
	[[ -n "$logfile" ]] && echo "$ts $msg" >> "$logfile"
}

# Logs a success message
logSuccess() {
	logMe "✅ $1"
}

# Logs a warning message
logWarn() {
	logMe "⚠️ $1"
}

# Logs an error message
logError() {
	logMe "❌ $1"
}

# Logs the closing banner and exits with the given code
exitScript() {
	/bin/rm -f "$dialog_command_file"

	logMe ""
	logMe "================================================================" "banner"
	if [[ "$1" -eq 0 ]]; then
		logMe " ✅ AD Maintenance Complete" "banner"
	else
		logMe " ❌ AD Maintenance Failed ($1)" "banner"
	fi
	logMe "================================================================" "banner"

	exit "$1"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Domain
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Returns 0 if the computer is bound to the expected domain
isDomainBound() {
	ad_domain=$(/usr/sbin/dsconfigad -show | /usr/bin/awk '/Active Directory Domain/ { print $5 }')
	[[ "$ad_domain" == "$expected_domain" ]]
}

# Returns 0 if the domain answers a ping
isDomainAccessible() {
	/sbin/ping -c 1 -t 5 "$expected_domain" &> /dev/null
}

# Force unbinds the computer from AD without needing credentials
unbindDomain() {
	/usr/sbin/dsconfigad -leave &> /dev/null
}

# Calls the Jamf bind policy by its custom trigger
bindDomain() {
	/usr/local/jamf/bin/jamf policy -trigger "$bind_trigger" &> /dev/null
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# swiftDialog
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Shows a yes/no prompt; returns 0 if the user clicks button 1
dialogConfirm() {
	"$dialog_bin" \
		--title "$dialog_title" \
		--bannerimage "colour=$dialog_banner_colour" \
		--bannertitle "$dialog_title" \
		--bannerheight 75 \
		--titlefont "colour=$dialog_title_colour" \
		--icon "$dialog_icon" \
		--message "$1" \
		--button1text "$2" \
		--button2text "$3" \
		--width 550 --height 325 \
		--moveable --ontop
}

# Shows a single message with an OK button
dialogMessage() {
	"$dialog_bin" \
		--title "$dialog_title" \
		--bannerimage "colour=$dialog_banner_colour" \
		--bannertitle "$dialog_title" \
		--bannerheight 75 \
		--titlefont "colour=$dialog_title_colour" \
		--icon "$dialog_icon" \
		--message "$1" \
		--button1text "OK" \
		--width 550 --height 325 \
		--moveable --ontop
}

# Opens the progress dialog in the background with one list item per step passed in
dialogProgressStart() {
	local listitems=()
	local step

	# Build a --listitem for each step, all starting as pending
	for step in "$@"; do
		listitems+=(--listitem "$step,status=pending")
	done

	/bin/rm -f "$dialog_command_file"
	/usr/bin/touch "$dialog_command_file"
	/bin/chmod 644 "$dialog_command_file"

	"$dialog_bin" \
		--title "$dialog_title" \
		--bannerimage "colour=$dialog_banner_colour" \
		--bannertitle "$dialog_title" \
		--bannerheight 75 \
		--titlefont "colour=$dialog_title_colour" \
		--icon "$dialog_icon" \
		--message "Working on it, hang tight..." \
		--commandfile "$dialog_command_file" \
		--button1text "Done" \
		--button1disabled \
		--width 550 --height 450 \
		--moveable --ontop \
		"${listitems[@]}" &

	dialog_pid=$!

	# Give swiftDialog a sec to start reading the command file
	/bin/sleep 1
}

# Updates a list item's status and status text by index
dialogStep() {
	echo "listitem: index: $1, status: $2, statustext: $3" >> "$dialog_command_file"
}

# Shows the result in the progress dialog, enables Done and waits for the user
dialogFinish() {
	echo "message: $1" >> "$dialog_command_file"
	echo "button1: enable" >> "$dialog_command_file"
	wait "$dialog_pid"
}

# Marks a step as failed, shows the error and exits
failStep() {
	logError "$2"
	dialogStep "$1" "fail" "Failed"
	dialogFinish "❌ $2. Nothing else was changed."
	exitScript 1
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Actions
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Checks the domain, unbinds, runs the bind policy and verifies
runRebind() {
	dialogProgressStart "Check domain connection" "Unbind from AD" "Run bind policy" "Verify bind"

	# Make sure the domain is reachable before tearing anything down
	dialogStep 0 "wait" "Pinging $expected_domain..."
	isDomainAccessible || failStep 0 "Unable to contact $expected_domain"
	logSuccess "Domain ping successful"
	dialogStep 0 "success" "Reachable"

	# Leave the domain
	dialogStep 1 "wait" "Unbinding..."
	unbindDomain || failStep 1 "Unbind failed"
	logSuccess "Unbound from $expected_domain"
	dialogStep 1 "success" "Unbound"

	# Hand off to the Jamf bind policy
	dialogStep 2 "wait" "Running trigger: $bind_trigger..."
	logMe "Running Jamf policy trigger: $bind_trigger..."
	bindDomain
	dialogStep 2 "success" "Policy ran"

	# Check that the bind policy actually bound us back
	dialogStep 3 "wait" "Checking..."
	isDomainBound || failStep 3 "Not bound after running the bind policy"
	logSuccess "Rebound to $expected_domain"
	dialogStep 3 "success" "Bound"

	dialogFinish "✅ This Mac computer is rebound to **$expected_domain**."
}

# Unbinds only
runUnbind() {
	dialogProgressStart "Unbind from AD"

	# Leave the domain
	dialogStep 0 "wait" "Unbinding..."
	unbindDomain || failStep 0 "Unbind failed"
	logSuccess "Unbound from $ad_domain"
	dialogStep 0 "success" "Unbound"

	dialogFinish "✅ This Mac computer is unbound from **$ad_domain**."
}

# Checks the domain, runs the bind policy and verifies
runBind() {
	dialogProgressStart "Check domain connection" "Run bind policy" "Verify bind"

	# Make sure the domain is reachable
	dialogStep 0 "wait" "Pinging $expected_domain..."
	isDomainAccessible || failStep 0 "Unable to contact $expected_domain"
	logSuccess "Domain ping successful"
	dialogStep 0 "success" "Reachable"

	# Hand off to the Jamf bind policy
	dialogStep 1 "wait" "Running trigger: $bind_trigger..."
	logMe "Running Jamf policy trigger: $bind_trigger..."
	bindDomain
	dialogStep 1 "success" "Policy ran"

	# Check that the bind policy actually bound us
	dialogStep 2 "wait" "Checking..."
	isDomainBound || failStep 2 "Not bound after running the bind policy"
	logSuccess "Bound to $expected_domain"
	dialogStep 2 "success" "Bound"

	dialogFinish "✅ This Mac computer is bound to **$expected_domain**."
}

####################################################################################################
#
# Do The Thing
#
####################################################################################################

/bin/mkdir -p "$log_dir"
[[ "$log_dir" == "$user_home"* ]] && /usr/sbin/chown -R "$logged_in_user" "$log_dir"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Begin Log
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "================================================================" "banner"
logMe " AD Maintenance" "banner"
logMe "================================================================" "banner"
logMe ""

# Bail if not running as root
if [[ $EUID -ne 0 ]]; then
	logError "Must be run as root"
	exitScript 1
fi

# Make sure someone is actually logged in to see the dialogs
if [[ -z "$logged_in_user" || "$logged_in_user" == "root" || "$logged_in_user" == "loginwindow" ]]; then
	logError "No user logged in"
	exitScript 1
fi

# Make sure swiftDialog is installed
if [[ ! -x "$dialog_bin" ]]; then
	logError "swiftDialog not found at $dialog_bin"
	exitScript 1
fi

logSuccess "Logged in user: $logged_in_user"
logSuccess "User home: $user_home"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# AD Maintenance
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " AD Maintenance" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

if [[ -n "$ad_domain" ]]; then
	logMe "Bound to $ad_domain"

	# Bound: offer a rebind first
	if dialogConfirm "This Mac computer is bound to **$ad_domain**.\n\nDo you want to rebind it?" "Rebind" "No"; then
		logMe "User chose to rebind"
		runRebind

	# Said no to rebind: offer an unbind
	elif dialogConfirm "Do you want to unbind this Mac computer from **$ad_domain** instead?" "Unbind" "No"; then
		logMe "User chose to unbind"
		runUnbind

	# Said no to both: nothing changed
	else
		logWarn "User declined rebind and unbind, nothing was changed"
		dialogMessage "Nothing was changed."
	fi
else
	logMe "Not bound to a domain"

	# Not bound: offer a bind, otherwise close quietly
	if dialogConfirm "This Mac computer isn't bound to Active Directory.\n\nDo you want to bind it to **$expected_domain**?" "Bind" "No"; then
		logMe "User chose to bind"
		runBind
	else
		logWarn "User declined bind, nothing was changed"
	fi
fi

####################################################################################################
#
# Exit
#
####################################################################################################

exitScript 0