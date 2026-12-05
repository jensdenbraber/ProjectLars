# Lars

The words used across the software for camper Lars: the Dashboard that shows the camper's state (tank levels, temperatures, power) and controls its appliances, the Pi and the programs it runs, the firmware in the Sensors, and the MQTT messages between them.

## Language

### Screens

**Dashboard**:
The app that shows Lars's state and controls, whichever screen it runs on.
_Avoid_: App, HUD, heads-up display

**Panel**:
The touchscreen mounted inside Lars.
_Avoid_: Display, screen, control panel, tablet

**Phone**:
A handheld device on Lars's Wi-Fi running the Dashboard.
_Avoid_: Mobile, client

**Overview**:
The Dashboard's first screen: every Reading and Appliance at a glance, in one shared priority order. Labelled "Overzicht" on screen.
_Avoid_: Home, home screen, main screen

**Area**:
A group of related Readings and Appliances with its own screen on the Dashboard. There are three: Water, Climate ("Klimaat") and Energy ("Energie").
_Avoid_: Category, section, tab, page

**Settings**:
The Dashboard screen for choosing the Pin mapping and for checking that every Appliance and Sensor in Lars responds. Labelled "Instellingen" on screen.
_Avoid_: Settings page, configuration, config, preferences

**Night screen**:
The Panel's screen at night: a dim clock and the polar bear on near-black, with no controls. A tap brings back the Overview.
_Avoid_: Night light, night mode, screensaver, sleep screen

### Hardware

**Pi**:
The computer in Lars that the Panel is attached to and that some Appliances and Sensors are wired to.
_Avoid_: Raspberry, server, controller

**Pin**:
A GPIO pin on the Pi that an Appliance or Sensor is wired to, named the way the Pi names it, such as GPIO17.
_Avoid_: Port, poort, aansluiting

**Pin mapping**:
Which Pin each Appliance's Positions are wired to, and whether each Appliance's relays switch on at 3.3 V or at 0 V, as chosen in Settings.
_Avoid_: Pin assignment, pin configuration, wiring, koppeling

### State

**Appliance**:
A device in Lars that the Dashboard switches, such as the boiler or the water pump.
_Avoid_: Actuator, device, apparaat

**Position**:
One of the fixed choices an Appliance can be put in, such as Uit, 50° or 70° for the boiler, or Uit and Aan for the water pump.
_Avoid_: Setting, mode, state, stand

**Sensor**:
A device in Lars that measures one or more Readings, such as the freezer's temperature sensor or the Fresh water level sensor.
_Avoid_: Meter, probe, device

**Reading**:
A value measured in Lars at a known moment, such as a tank level or a temperature.
_Avoid_: Sensor value, measurement, meting

**History**:
The past Readings and Appliance states Lars keeps, as charted on an Area screen. Labelled "Verloop" on screen.
_Avoid_: Trend, log, chart, geschiedenis

**Command**:
What the Dashboard sends Lars to put an Appliance in a position, such as the boiler to 70°. Only a tap sends one; opening or reconnecting the Dashboard never does.
_Avoid_: Action, instruction, opdracht

**Stale**:
Said of a Reading, or of Lars's report of an Appliance's state, that is older than its maximum age by Lars's clock: about three times the interval its sensor or Appliance normally reports at.
_Avoid_: Old, expired, outdated, verouderd

**Lars's clock**:
The clock Lars stamps its Readings, History and Appliance reports with, kept by the Pi. It can be wrong after the Pi starts without internet, until it is next set ("gelijkgezet") from the internet. Labelled "Klok van Lars" on screen.
_Avoid_: Pi time, system time, server time

### Warnings

**Warning**:
A condition in Lars that the Dashboard draws attention to, such as Fresh water running low or the freezer getting too warm. Every Warning is either a Caution or an Alarm.
_Avoid_: Alert, notification, melding

**Caution**:
A Warning to plan ahead for, such as Fresh water getting low. Labelled "Let op" on screen.
_Avoid_: Notice, low warning

**Alarm**:
A Warning to act on now, such as the freezer starting to thaw. Labelled "Alarm" on screen.
_Avoid_: Critical, urgent warning

### Water

**Fresh water**:
The water Lars carries for the taps, shower and drinking.
_Avoid_: Clean water, drinking water, schoon water, tap water

**Gray water**:
Waste water collected from Lars's sinks and shower.
_Avoid_: Waste water, dirty water

### Power

**Leisure battery**:
The battery that powers Lars's living area.
_Avoid_: Household battery, auxiliary battery, house battery

**Starter battery**:
The battery that starts Lars's engine.
_Avoid_: Starting battery, vehicle battery

**Shore power**:
Mains electricity Lars draws from a hook-up at a Pitch.
_Avoid_: Hook-up, mains, walstroom, 230V

### Places

**Pitch**:
The spot where Lars is parked for a stay, at a campsite or elsewhere.
_Avoid_: Site, spot, standplaats

**Service point**:
A place where Lars fills Fresh water and empties Gray water.
_Avoid_: Dump station, servicepunt, lozingspunt
