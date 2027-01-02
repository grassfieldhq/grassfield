"""The four hours of the artwork: where the sun (or the moon) stands, and how the picture is developed. Linear light, metres.

The bearings (degrees, 0 straight ahead, positive to the right) and the elevations put the light where the artwork's own sun is
(artwork.grassfield<Phase>LightSunAt), except by day: there it stands beside the picture, as a photographer would have it.
"""

SUNS = {
    "dawn": dict(elevation=6.0, bearing=-12.5, sun=(1.0, 0.56, 0.27), power=3.6, aerosol=1.5, sky=1.0),
    "day": dict(elevation=27.0, bearing=78.0, sun=(1.0, 0.90, 0.76), power=6.2, aerosol=0.9, sky=1.0),
    "evening": dict(elevation=8.4, bearing=12.5, sun=(1.0, 0.60, 0.30), power=4.4, aerosol=1.9, sky=1.0),
    "night": dict(elevation=14.9, bearing=-16.0, sun=(0.70, 0.82, 1.0), power=0.9, aerosol=0.5, sky=0.07),
}

LOOKS = {
    "dawn": dict(exposure=1.25, even=0.34, sun_gain=1.35, sky_gain=1.0, saturation=1.18, disc=9.0, rays=0.26,
                 sky_top=(0.34, 0.40, 0.66), sky_low=(1.02, 0.74, 0.64), balance=(1.04, 0.97, 1.03),
                 cloud_sun=(0.46, 0.21, 0.13), cloud_sky=(0.115, 0.115, 0.185), cloud_haze=2.0e-5, wind=2.0e-4,
                 haze=(0.120, 0.112, 0.160), haze_sun=(0.30, 0.15, 0.085), haze_density=4.6e-5,
                 mist=(0.225, 0.205, 0.270), mist_sun=(0.50, 0.27, 0.16), mist_density=5.0e-3, mist_top=-20.0, mist_relief=46.0, mist_lid=8.0),
    "day": dict(shadows=0.80, exposure=1.16, even=0.24, sun_gain=1.0, sky_gain=0.95, saturation=1.10, disc=0.0, rays=0.0,
                sky_top=(0.80, 0.88, 1.00), sky_low=(1.0, 1.0, 1.0), balance=(1.02, 1.0, 0.98),
                cloud_sun=(0.62, 0.595, 0.55), cloud_sky=(0.30, 0.37, 0.47), cloud_haze=1.8e-5, wind=2.0e-4,
                haze=(0.235, 0.330, 0.470), haze_sun=(0.12, 0.11, 0.09), haze_density=3.2e-5,
                mist=(0.42, 0.50, 0.60), mist_sun=(0.16, 0.15, 0.12), mist_density=2.2e-4, mist_top=-95.0, mist_relief=40.0, mist_lid=24.0),
    "evening": dict(exposure=1.15, even=0.30, sun_gain=1.25, sky_gain=0.9, saturation=1.05, disc=10.0, rays=0.24,
                    sky_top=(0.29, 0.40, 0.66), sky_low=(1.18, 0.66, 0.36), balance=(1.10, 0.97, 0.84),
                    cloud_sun=(0.62, 0.25, 0.085), cloud_sky=(0.115, 0.100, 0.145), cloud_haze=2.2e-5, wind=2.0e-4,
                    haze=(0.125, 0.100, 0.115), haze_sun=(0.34, 0.16, 0.065), haze_density=3.4e-5,
                    mist=(0.170, 0.130, 0.135), mist_sun=(0.52, 0.25, 0.10), mist_density=1.8e-3, mist_top=-42.0, mist_relief=34.0, mist_lid=10.0),
    "night": dict(exposure=1.45, even=0.26, sun_gain=0.55, sky_gain=1.0, saturation=0.80, disc=0.0, rays=0.0, stars=1.0, moon=1.0,
                  sky_top=(0.16, 0.20, 0.27), sky_low=(0.34, 0.40, 0.48), balance=(0.96, 1.0, 1.06),
                  cloud_sun=(0.022, 0.026, 0.033), cloud_sky=(0.0065, 0.0085, 0.013), cloud_haze=2.0e-5, wind=2.0e-4,
                  haze=(0.0085, 0.0125, 0.0210), haze_sun=(0.006, 0.007, 0.010), haze_density=4.5e-5,
                  mist=(0.0210, 0.0270, 0.0390), mist_sun=(0.012, 0.015, 0.020), mist_density=3.5e-3, mist_top=-26.0, mist_relief=30.0, mist_lid=8.0),
}
# The dark appearance shows the same place, held darker, as its hour would be a little later: dark enough for the menu bar's light text
# (gate A2, 4.5:1 over the top of the sky; measured by ship.py).
DARK = {"dawn": (0.38, 0.92), "day": (0.29, 0.86), "evening": (0.32, 0.92), "night": (0.62, 0.92)}


def look_for(phase, appearance="light"):
    look = dict(LOOKS[phase])
    if appearance == "dark":
        exposure, saturation = DARK[phase]
        look["exposure"] *= exposure
        look["saturation"] *= saturation
    return look


for _name, _look in LOOKS.items():
    _look.update(elevation=SUNS[_name]["elevation"], bearing=SUNS[_name]["bearing"])
