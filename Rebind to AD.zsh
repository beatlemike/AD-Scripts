#!/bin/zsh --no-rcs

####################################################################################################
#
# Rebind to AD
#
####################################################################################################
#
# Description
#
#   Unbinds a Mac computer from Active Directory and calls the Jamf bind policy to rebind it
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
log_name="Rebind to AD $(/bin/date "+%Y-%m-%d %H.%M.%S").log"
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
	logMe ""
	logMe "================================================================" "banner"
	if [[ "$1" -eq 0 ]]; then
		logMe " ✅ Rebind to AD Complete" "banner"
	else
		logMe " ❌ Rebind to AD Failed ($1)" "banner"
	fi
	logMe "================================================================" "banner"

	exit "$1"
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Domain Checks
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Returns 0 if the computer is bound to the expected domain
isDomainBound() {
	[[ "$ad_domain" == "$expected_domain" ]]
}

# Returns 0 if the domain answers a ping
isDomainAccessible() {
	/sbin/ping -c 1 -t 5 "$expected_domain" &> /dev/null
}

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Unbind & Rebind
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

# Force unbinds the computer from AD without needing credentials
unbindDomain() {
	/usr/sbin/dsconfigad -leave &> /dev/null
}

# Calls the Jamf bind policy by its custom event trigger
rebindDomain() {
	/usr/local/jamf/bin/jamf policy -trigger "$bind_trigger" &> /dev/null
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
logMe " Rebind to AD" "banner"
logMe "================================================================" "banner"
logMe ""

# Bail if not running as root
if [[ $EUID -ne 0 ]]; then
	logError "Must be run as root"
	exitScript 1
fi

logSuccess "Logged in user: $logged_in_user"
logSuccess "User home: $user_home"
logMe ""

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Domain Checks
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe "----------------------------------------------------------------" "banner"
logMe " Domain Checks" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

# Make sure we're bound to the right domain before tearing anything down
if isDomainBound; then
	logSuccess "Bound to $expected_domain"
else
	logError "Not bound to $expected_domain (current: ${ad_domain:-none})"
	exitScript 1
fi

# Make sure the domain is reachable so the rebind has a shot
if isDomainAccessible; then
	logSuccess "Domain ping successful"
else
	logError "Unable to contact $expected_domain"
	exitScript 1
fi

# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
# Unbind & Rebind
# # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #

logMe ""
logMe "----------------------------------------------------------------" "banner"
logMe " Unbind & Rebind" "banner"
logMe "----------------------------------------------------------------" "banner"
logMe ""

# Leave the domain
logMe "Unbinding from $expected_domain..."
if unbindDomain; then
	logSuccess "Unbound from $expected_domain"
else
	logError "Unbind failed"
	exitScript 1
fi

# Hand off to the Jamf bind policy
logMe "Running Jamf policy trigger: $bind_trigger..."
rebindDomain

# Check that the bind policy actually bound us back
ad_domain=$(/usr/sbin/dsconfigad -show | /usr/bin/awk '/Active Directory Domain/ { print $5 }')
if isDomainBound; then
	logSuccess "Rebound to $expected_domain"
else
	logError "Not bound after running the bind policy"
	exitScript 1
fi

####################################################################################################
#
# Exit
#
####################################################################################################

exitScript 0
