#!/usr/bin/python3
"""WSGI entry point for Mistral under uwsgi.

mistral-wsgi-api calls init_wsgi(), which parses an empty argument list and
therefore ignores /etc/mistral/mistral.conf. Load the config first, then build
the Pecan application.
"""
from mistral import config as mistral_config

mistral_config.parse_args(["--config-file", "/etc/mistral/mistral.conf"])

from mistral.api import app  # noqa: E402

application = app.setup_app()
