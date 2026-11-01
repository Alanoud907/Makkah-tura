"""Only catalog place assets are public; never derive an origin from request headers."""
import re
from pathlib import Path
from urllib.parse import urlsplit
from flask import abort, send_file

_NAME = re.compile(r"[A-Za-z0-9_-]+\.(?:png|jpg|jpeg|webp)", re.ASCII)


def configure_images(app, root, origin=''):
    root = Path(root).resolve()
    origin = origin.strip().rstrip('/')
    if origin:
        url = urlsplit(origin)
        if (url.scheme != 'https' or not url.hostname or url.username or url.password
                or url.path or url.query or url.fragment or any(c.isspace() for c in origin)
                or '\\' in origin or '%' in origin):
            raise ValueError('PUBLIC_BASE_URL must be an exact HTTPS origin')
        # Validate the port too; malformed values must fail at startup.
        url.port
    app.config['PUBLIC_BASE_URL'] = origin

    def asset(value):
        if not isinstance(value, str) or not value.startswith('assets/images/places/'):
            return None
        name = value[len('assets/images/places/'):]
        if not _NAME.fullmatch(name):
            return None
        path = root / name
        # No symlinks, hidden files, subdirectories or files outside this directory.
        if path.is_symlink() or not path.is_file() or path.resolve().parent != root:
            return None
        return path

    def image_url(value):
        path = asset(value)
        return origin + '/media/places/' + path.name if origin and path else None

    @app.get('/media/places/<path:name>')
    def public_place_image(name):
        path = asset('assets/images/places/' + name)
        if path is None:
            abort(404)
        response = send_file(path, conditional=True, max_age=3600)
        response.headers['X-Content-Type-Options'] = 'nosniff'
        return response

    def is_placeholder(value):
        """True for neutral stand-in graphics (file name starts with 'placeholder_'), never a real photo."""
        path = asset(value)
        return bool(path and path.name.startswith('placeholder_'))

    image_url.is_placeholder = is_placeholder
    return image_url
