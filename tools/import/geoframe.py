"""Explicit preparation frames for Angers; no runtime coordinate migration.

EPSG:2154 is a projection of RGF93 geographic coordinates (EPSG:4171).
The legacy archives label their geographic coordinates WGS84. Interpreting those
numbers as RGF93 does NOT perform an epoch/datum transformation or improve their
accuracy. Heights must already be normal heights in IGN69 (EPSG:5720): this
module deliberately never converts an ellipsoidal/GNSS height to IGN69.

The Lambert constants are the EPSG:2154/IGN Lambert conformal conic definition.
Projection arithmetic is checked against independent PROJ control coordinates
in tests/test_angers_geoframe.py. Only metropolitan-France inputs are accepted.
"""
from dataclasses import dataclass
import math

LEGACY_EARTH_M = 6371008.8
FRAME_VERSION = 1
ELLIPSOID_E = 0.0818191910428158  # GRS80
LAMBERT_N = 0.7256077650532670
LAMBERT_C = 11754255.426096
LAMBERT_XS = 700000.0
LAMBERT_YS = 12655612.049876
LAMBERT_LON0 = math.radians(3.0)


def finite_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def _numbers(*values):
    if not all(map(finite_number, values)):
        raise ValueError("coordinates must be finite numbers")


def _geographic(lat, lon):
    _numbers(lat, lon)
    # This utility is intentionally scoped to the metropolitan-France pipeline.
    if not 41 <= lat <= 52 or not -10 <= lon <= 11:
        raise ValueError("coordinate outside the supported metropolitan-France domain")


def geographic_to_lambert93(lat, lon):
    """RGF93 geographic degrees (latitude, longitude) -> EPSG:2154 (E, N) m."""
    _geographic(lat, lon)
    phi = math.radians(lat)
    es = ELLIPSOID_E * math.sin(phi)
    iso = math.log(math.tan(math.pi / 4 + phi / 2)) - ELLIPSOID_E / 2 * math.log((1 + es) / (1 - es))
    radius = LAMBERT_C * math.exp(-LAMBERT_N * iso)
    gamma = LAMBERT_N * (math.radians(lon) - LAMBERT_LON0)
    return LAMBERT_XS + radius * math.sin(gamma), LAMBERT_YS - radius * math.cos(gamma)


def lambert93_to_geographic(easting, northing):
    """EPSG:2154 (E, N) m -> RGF93 geographic degrees (latitude, longitude)."""
    _numbers(easting, northing)
    dx, dy = easting - LAMBERT_XS, LAMBERT_YS - northing
    radius = math.hypot(dx, dy)
    if radius <= 0:
        raise ValueError("invalid Lambert radius")
    iso = -math.log(radius / LAMBERT_C) / LAMBERT_N
    lon = math.degrees(LAMBERT_LON0 + math.atan2(dx, dy) / LAMBERT_N)
    # Refuse extreme inputs before exp() can overflow.
    if not -3 < iso < 3:
        raise ValueError("coordinate outside the supported metropolitan-France domain")
    phi = 2 * math.atan(math.exp(iso)) - math.pi / 2
    for _ in range(20):
        es = ELLIPSOID_E * math.sin(phi)
        updated = 2 * math.atan(math.exp(iso) * ((1 + es) / (1 - es)) ** (ELLIPSOID_E / 2)) - math.pi / 2
        if abs(updated - phi) < 1e-14:
            phi = updated
            break
        phi = updated
    lat = math.degrees(phi)
    _geographic(lat, lon)
    return lat, lon


@dataclass(frozen=True)
class LegacyFrame:
    """The shipped engine/import frame, with its exact existing radius and axes.

    fwd/inv operate on horizontal (x,z), +x east, +z south. The explicit adapter
    operates on (x,z,y) <-> (E,N,H), with y = H - alt0. Canonical and legacy
    coordinates are never interchangeable, even though both are in metres.
    """
    lat0: float
    lon0: float
    alt0: float

    def __post_init__(self):
        _geographic(self.lat0, self.lon0)
        _numbers(self.alt0)

    @classmethod
    def from_network(cls, network):
        origin = network.get("origin")
        if not isinstance(origin, list) or len(origin) != 2 or "alt0" not in network:
            raise ValueError("network requires geographic origin [lat,lon] and explicit alt0")
        return cls(origin[0], origin[1], network["alt0"])

    def fwd(self, lat, lon):
        _geographic(lat, lon)
        return (math.radians(lon - self.lon0) * LEGACY_EARTH_M * math.cos(math.radians(self.lat0)),
                -math.radians(lat - self.lat0) * LEGACY_EARTH_M)

    def inv(self, x, z):
        _numbers(x, z)
        lat = self.lat0 - math.degrees(z / LEGACY_EARTH_M)
        lon = self.lon0 + math.degrees(x / (LEGACY_EARTH_M * math.cos(math.radians(self.lat0))))
        _geographic(lat, lon)
        return lat, lon

    def legacy_to_projected(self, x, z, y):
        """Legacy (x,z,y) -> canonical absolute (E,N,H_IGN69 assumed), metres."""
        _numbers(y)
        easting, northing = geographic_to_lambert93(*self.inv(x, z))
        return easting, northing, y + self.alt0

    def projected_to_legacy(self, easting, northing, height):
        """Canonical absolute (E,N,H_IGN69) -> legacy (x,z,y), metres."""
        _numbers(height)
        x, z = self.fwd(*lambert93_to_geographic(easting, northing))
        return x, z, height - self.alt0

    def affine_to(self, target):
        """Existing CityScene contract between two legacy frames, in Godot XYZ.

        Different line origins are supported, including Angers B. Translation
        alone is insufficient because horizontal scale depends on latitude.
        """
        if not isinstance(target, LegacyFrame):
            raise ValueError("target must be an explicit LegacyFrame")
        x, z = target.fwd(self.lat0, self.lon0)
        return {"scale_xyz": [math.cos(math.radians(target.lat0)) / math.cos(math.radians(self.lat0)), 1.0, 1.0],
                "translation_xyz_m": [x, self.alt0 - target.alt0, z]}

    def reframe(self, x, z, y, target):
        """Legacy (x,z,y) -> another explicit legacy frame, without migration."""
        _numbers(y)
        affine = self.affine_to(target)
        sx, _, _ = affine["scale_xyz"]
        dx, dy, dz = affine["translation_xyz_m"]
        _numbers(x, z)
        return x * sx + dx, z + dz, y + dy

    def descriptor(self):
        return {
            "version": FRAME_VERSION,
            "runtime_frame": "legacy_spherical_local_x_east_z_south",
            "runtime_migration_active": False,
            "origin_lat_lon": [self.lat0, self.lon0],
            "alt0_m": self.alt0,
            "earth_radius_m": LEGACY_EARTH_M,
            "preparation_horizontal_crs": "EPSG:2154",
            "preparation_vertical_crs": "EPSG:5720",
            "geographic_projection_input": "EPSG:4171 RGF93; WGS84 archive numbers assumed RGF93",
            "datum_epoch_transform_applied": False,
            "vertical_transform_applied": False,
            "height_policy": "IGN69 normal heights assumed from source; never accept GNSS ellipsoidal heights implicitly",
            "adapter_order": {"legacy": ["x_east", "z_south", "y_relative"], "projected": ["easting", "northing", "height_IGN69"]},
        }
