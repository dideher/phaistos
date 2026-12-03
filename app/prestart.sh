#! /usr/bin/env sh

if [ "${RUN_MIGRATIONS:-true}" = "true" ] ; then
    echo "${0}: running migrations."
    python manage.py migrate --noinput
fi

echo "${0}: collecting statics."
python manage.py collectstatic --noinput
