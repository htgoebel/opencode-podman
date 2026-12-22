#!/bin/bash
set -euo pipefail

usage() {
	cat <<-EOT
		Usage: $(basename "$0") [--dry-run] [--max-age DAYS] OWNER/REPOSITORY [PACKAGE]

		Delete GHCR container package versions older than the configured number of days.

		Arguments:
		  OWNER/REPOSITORY  Repository whose owner owns the package (required)
		  PACKAGE           Container package name (default: opencode)

		Options:
		  --dry-run         List versions to delete without deleting them
		  --max-age DAYS    Maximum age in days (default: 30)
		  -h, --help        Display this help message and exit
	EOT
}

DRY_RUN=false
MAX_AGE_DAYS="${MAX_AGE_DAYS:-30}"
while [[ $# -gt 0 ]]; do
	case "$1" in
	--help | -h)
		usage
		exit 0
		;;
	--dry-run)
		DRY_RUN=true
		shift
		;;
	--max-age)
		if [ $# -lt 2 ]; then
			echo "Error: --max-age requires a number of days." >&2
			usage >&2
			exit 1
		fi
		MAX_AGE_DAYS="$2"
		shift 2
		;;
	--max-age=*)
		MAX_AGE_DAYS="${1#*=}"
		shift
		;;
	--)
		shift
		break
		;;
	*)
		break
		;;
	esac
done

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
	usage >&2
	exit 1
fi

REPOSITORY="$1"
PACKAGE_NAME="${2:-opencode}"

if [[ ! "$REPOSITORY" =~ ^[^/]+/[^/]+$ ]]; then
	echo "Error: OWNER/REPOSITORY must have the form owner/repository." >&2
	usage >&2
	exit 1
fi

if [[ ! "$PACKAGE_NAME" =~ ^[a-z0-9][a-z0-9._-]*$ ]]; then
	echo "Error: PACKAGE must be a valid lowercase container package name." >&2
	usage >&2
	exit 1
fi

if [[ ! "$MAX_AGE_DAYS" =~ ^[1-9][0-9]*$ ]]; then
	echo "Error: MAX_AGE_DAYS must be a positive integer." >&2
	exit 1
fi

for command in gh jq; do
	if ! command -v "$command" >/dev/null 2>&1; then
		echo "Error: $command not found. Install $command first." >&2
		exit 1
	fi
done

OWNER="${REPOSITORY%%/*}"
OWNER_TYPE=$(gh api "repos/$REPOSITORY" --jq '.owner.type')
case "$OWNER_TYPE" in
User)
	OWNER_ENDPOINT="users/$OWNER"
	;;
Organization)
	OWNER_ENDPOINT="orgs/$OWNER"
	;;
*)
	echo "Error: unsupported repository owner type: $OWNER_TYPE" >&2
	exit 1
	;;
esac

PACKAGE_ENDPOINT="$OWNER_ENDPOINT/packages/container/$PACKAGE_NAME"
VERSIONS_JSON=$(gh api --paginate --slurp "$PACKAGE_ENDPOINT/versions?per_page=100" | jq '[.[][]]')
MAX_AGE_SECONDS=$((MAX_AGE_DAYS * 86400))
VERSIONS_TO_DELETE=$(printf '%s' "$VERSIONS_JSON" | jq -r --argjson max_age_seconds "$MAX_AGE_SECONDS" '
	def created: .created_at | fromdateiso8601;
	def tags: .metadata.container.tags // [];
	if length == 0 then
		empty
	else
		if any(.[]; .id == null or .created_at == null) then
			error("package version is missing id or created_at")
		else
			(max_by(created) | .id) as $newest_id
			| .[]
			| select(created < (now - $max_age_seconds))
			| select(.id != $newest_id)
			| select((tags | index("latest")) == null)
			| .id
		end
	end
')

if [ -z "$VERSIONS_TO_DELETE" ]; then
	echo "No GHCR package versions older than $MAX_AGE_DAYS days to delete."
	exit 0
fi

count=0
while IFS= read -r version_id; do
	if [ -z "$version_id" ]; then
		continue
	fi
	if [ "$DRY_RUN" = true ]; then
		echo "Would delete GHCR package version $version_id"
	else
		gh api --method DELETE "$PACKAGE_ENDPOINT/versions/$version_id"
		echo "Deleted GHCR package version $version_id"
	fi
	count=$((count + 1))
done <<< "$VERSIONS_TO_DELETE"

echo "$count GHCR package version(s) selected for deletion."
