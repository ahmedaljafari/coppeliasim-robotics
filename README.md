# Robotics exercises in CoppeliaSim

Small Lua and Python scripts that build their own mechanisms in CoppeliaSim and move them. Comments and console messages are in Romanian.

| Script | What it shows |
|---|---|
| [brat_robotic_2DOF.lua](brat_robotic_2DOF.lua) | A planar two-joint arm that draws the path of its tip |
| [brat_robotic_cinematica.lua](brat_robotic_cinematica.lua) | Forward and inverse kinematics of the same arm, compared with the simulated tip position |
| [brat_senzor_culoare.lua](brat_senzor_culoare.lua) | The arm carries a camera over four cubes and names their colours |
| [sortare_culori_irb140.lua](sortare_culori_irb140.lua) | An ABB IRB 140 sorts cubes from a conveyor into bins by colour |
| [mecanism_patru_bare.lua](mecanism_patru_bare.lua) | A crank-rocker four-bar linkage with a traced coupler point |
| [mecanism_patru_bare.py](mecanism_patru_bare.py) | The same linkage, built from Python over the remote API |

## Example: kinematics check

Output of `brat_robotic_cinematica.lua`. The formula and the simulation agree to the four decimals printed:

```
t= 0.55 s  phi1=  45.62  phi2=  73.67 grd | formula: x=0.1329 y=0.5475 | simulare: x=0.1329 y=0.5475
t= 1.05 s  phi1=  59.82  phi2=  36.13 grd | formula: x=0.1700 y=0.6441 | simulare: x=0.1700 y=0.6441
```

## Run a Lua script

1. Open a new scene in CoppeliaSim.
2. Add a simulation script (non-threaded, Lua) and paste the code at the end.
3. Press Play.

`sortare_culori_irb140.lua` first needs two models from the model browser: *ABB IRB 140* and *generic conveyor (efficient)*.

For the Python script, run `pip install coppeliasim-zmqremoteapi-client`, open CoppeliaSim, then start the script.

## Status

Run on CoppeliaSim Edu 4.10 without script errors.

Known issue: in `sortare_culori_irb140.lua` the bins are solid discs, so a released cube can slide off. In a 25 s test the robot carried a blue cube to the blue bin, but the cube came to rest beside it. The bins need walls.
