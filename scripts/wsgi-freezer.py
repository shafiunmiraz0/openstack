#!/usr/bin/python3
"""WSGI entry point for Freezer under uwsgi.

freezer-api-wsgi's initialize_app() parses sys.argv, which is uwsgi's argv
when the module is imported. Point it at the rendered config file explicitly.
"""
import sys

sys.argv = [
    "freezer-api",
    "--config-file",
    "/etc/freezer/freezer-api.conf",
]

from freezer_api.service import initialize_app  # noqa: E402

application = initialize_app()
