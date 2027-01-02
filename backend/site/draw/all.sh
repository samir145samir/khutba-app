# all pictures of the first screen, day and night
cd "$(dirname "$0")"; O=${1:-out}; mkdir -p $O
for n in 0 1; do s=$([ $n = 1 ] && echo -night || true)
node bake.cjs room $n 1.5 470 90 980 1060 $O/room-tall$s.png & node bake.cjs room $n 1.5 -20 90 1700 1060 $O/room-wide$s.png &
node bake.cjs imamArm $n 3 -50 -55 70 75 $O/imam-arm$s.png 0 & node bake.cjs imamHead $n 3 -24 -44 52 62 $O/imam-head$s.png 0 &
node bake.cjs manBody $n 1.7 -70 300 580 350 $O/man-body$s.png 0 & node bake.cjs manHead $n 1.7 140 170 156 214 $O/man-head$s.png 0 & node bake.cjs hands $n 2 -50 290 330 240 $O/hands$s.png 0 & wait; done
