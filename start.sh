#! /usr/bin/env sh
set -e

# If there's a prestart.sh script in the /app directory, run it before starting
PRE_START_PATH=/app/prestart.sh
echo "Checking for script in $PRE_START_PATH"
if [ -f $PRE_START_PATH ] ; then
    echo "Running script $PRE_START_PATH"
    . "$PRE_START_PATH"
else 
    echo "There is no script $PRE_START_PATH"
fi

# Apply database migrations (set RUN_MIGRATIONS=false when they are run
# elsewhere, e.g. by the Helm chart's migration Job)
if [ "${RUN_MIGRATIONS:-true}" = "true" ] ; then
    echo "Running database migrations"
    python /app/manage.py migrate --noinput
else
    echo "Skipping database migrations (RUN_MIGRATIONS=${RUN_MIGRATIONS})"
fi

# Start Gunicorn
gunicorn -c "$GUNICORN_CONF" "$APP_MODULE" &
nginx -g "daemon off;"
