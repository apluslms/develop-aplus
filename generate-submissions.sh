#!/bin/bash

# User ID range to generate submissions for
MIN_USER_ID=7
MAX_USER_ID=16

# Create utils/submission-generator/config.yaml if it doesn't exist yet
if ! [ -f "utils/submission-generator/config.yaml" ]; then
    echo "Creating 'utils/submission-generator/config.yaml' from 'utils/submission-generator/config.example.yaml' since it does not exist yet..."
    cp utils/submission-generator/config.example.yaml utils/submission-generator/config.yaml
fi

# --verbosity 0 suppresses the "N objects imported automatically" banner that
# manage.py shell writes to stdout (Django >= 5.2), and the grep keeps only the
# token lines, so shell output can never be mistaken for tokens.
output=$(docker exec --user aplus aplus-plus-1 bash -c "
python3 manage.py shell --verbosity 0 <<EOF
from userprofile.models import UserProfile
from rest_framework.authtoken.models import Token
userprofiles = UserProfile.objects.filter(id__range=($MIN_USER_ID, $MAX_USER_ID))
for userprofile in userprofiles:
    token, _created = Token.objects.get_or_create(user=userprofile.user)
    print(token.key)
EOF
" 2> /dev/null)
docker_status=$?
if [ $docker_status -ne 0 ]; then
    echo "Failed to retrieve API tokens from the 'plus' container." >&2
    exit "$docker_status"
fi

# Keep only token lines from the shell output.
output=$(printf '%s\n' "$output" | grep -E '^[0-9a-f]{40}$')

# Store the tokens in an array
tokens=($output)

if [ ${#tokens[@]} -eq 0 ]; then
    echo "No API tokens were retrieved. Is the 'plus' container running and are there" >&2
    echo "user profiles in the range $MIN_USER_ID..$MAX_USER_ID?" >&2
    exit 1
fi

# Pass the tokens as command line arguments
python3 utils/submission-generator/submit.py "${tokens[@]}"
