#!/usr/bin/env bash
# One-time SonarQube setup through its Web API, so the configuration lives in git like JCasC does for Jenkins.
# Run on the VM after the first start of the sonarqube container (see infra/README.md, SonarQube section):
#
#   infra/sonarqube/setup.sh
#
# It asks for a new admin password, then:
#   1. replaces the default admin/admin password
#   2. forces login for everything and makes new projects private
#   3. creates the two projects analyzed by the pipeline
#   4. creates the "Buy-01" quality gate and makes it the default
#   5. creates a "jenkins" user that can only run analyses on those two projects, and prints its token
#
# Safe to run again: steps that already happened print "skipped" and the script goes on.
set -uo pipefail

SONAR_URL="${SONAR_URL:-http://127.0.0.1:9000}"
GATE="Buy-01"

read -rsp "New SonarQube admin password (12+ chars, upper, lower, digit, symbol): " ADMIN_PASSWORD
echo

# POST to the Web API as admin. Prints "ok" or the error, never stops the script.
api() {
  local path="$1"
  shift
  local response
  response=$(curl -s -w '\n%{http_code}' -u "admin:${ADMIN_PASSWORD}" -X POST "${SONAR_URL}/api/${path}" "$@")
  local code="${response##*$'\n'}"
  local body="${response%$'\n'*}"
  if [ "$code" -lt 300 ]; then
    echo "ok       ${path}"
  else
    echo "skipped  ${path}: HTTP ${code} ${body}"
  fi
}

echo "1. Admin password"
curl -s -o /dev/null -w "   change_password: HTTP %{http_code} (401 means it was already changed)\n" \
  -u admin:admin -X POST "${SONAR_URL}/api/users/change_password" \
  --data-urlencode "login=admin" \
  --data-urlencode "previousPassword=admin" \
  --data-urlencode "password=${ADMIN_PASSWORD}"

# Stop here if the password is wrong: every call below would fail with an empty 401.
if ! curl -s -u "admin:${ADMIN_PASSWORD}" "${SONAR_URL}/api/users/current" | grep -q '"isLoggedIn":true'; then
  echo "Login as admin failed: wrong password, or the admin account was renamed. Nothing was changed."
  exit 1
fi

echo "2. Access"
# Nothing is visible without logging in, not even the list of projects.
api settings/set -d key=sonar.forceAuthentication -d value=true
api projects/update_default_visibility -d projectVisibility=private

echo "3. Projects"
api projects/create -d project=buy-01-backend --data-urlencode "name=Buy-01 backend" -d visibility=private
api projects/create -d project=buy-01-frontend --data-urlencode "name=Buy-01 frontend" -d visibility=private

echo "4. Quality gate"
# A new gate starts with Sonar's "Clean as You Code" conditions, all on new code:
#   no new issue at all, every new security hotspot reviewed, new code 80% covered, at most 3% duplicated,
#   and ratings A for reliability, security and maintainability.
# New code means "everything since the previous analysis": the Jenkinsfile sends the commit id as the
# project version, and the default new code definition is "previous version".
api qualitygates/create --data-urlencode "name=${GATE}"
# Added on the whole code base: an existing vulnerability or bug blocks every build until it is fixed.
api qualitygates/create_condition --data-urlencode "gateName=${GATE}" -d metric=security_rating -d op=GT -d error=1
api qualitygates/create_condition --data-urlencode "gateName=${GATE}" -d metric=reliability_rating -d op=GT -d error=1
api qualitygates/set_as_default --data-urlencode "name=${GATE}"

echo "5. Jenkins user"
# A random password nobody keeps: this user never logs in, it only uses its token.
JENKINS_PASSWORD="$(openssl rand -base64 24)Aa1!"
api users/create -d login=jenkins --data-urlencode "name=Jenkins CI" \
  --data-urlencode "password=${JENKINS_PASSWORD}" -d local=true
for key in buy-01-backend buy-01-frontend; do
  # scan: send analysis reports. user (Browse): read the gate result the scanner waits for.
  api permissions/add_user -d login=jenkins -d "projectKey=${key}" -d permission=scan
  api permissions/add_user -d login=jenkins -d "projectKey=${key}" -d permission=user
done
# Only admins may analyze or create projects globally. By default every logged-in user can create projects.
api permissions/remove_group -d groupName=sonar-users -d permission=provisioning
api permissions/remove_group -d groupName=sonar-users -d permission=scan

echo
echo "Token for Jenkins (put it in infra/.env as SONAR_TOKEN, it is shown only once):"
curl -s -u "admin:${ADMIN_PASSWORD}" -X POST "${SONAR_URL}/api/user_tokens/generate" \
  -d login=jenkins -d "name=jenkins-$(date +%Y%m%d-%H%M%S)" -d type=USER_TOKEN \
  | sed -n 's/.*"token":"\([^"]*\)".*/   \1/p'

