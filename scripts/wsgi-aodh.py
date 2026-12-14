#!/usr/bin/python3
"""WSGI entry point for Aodh under uwsgi.

Debian ships /usr/share/aodh/app.wsgi, but it calls build_wsgi_app(argv=[])
which never loads /etc/aodh/aodh.conf. Pass the config file explicitly so the
service sees its database and Keystone credentials.
"""
from aodh.api.app import build_wsgi_app

application = build_wsgi_app(argv=["--config-file", "/etc/aodh/aodh.conf"])
