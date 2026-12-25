D=packages/TelegramHost/.build/x86_64-unknown-linux-gnu/debug
try() {
  id=$1; size=$2; limit=$3; n=$id-$size
  H=$(mktemp -d); mkdir -p $H/s out
  export HOME=$H XDG_CONFIG_HOME=$H XDG_DATA_HOME=$H SWIFT_BACKTRACE=enable=yes,color=no,threads=all,limit=40,interactive=no
  s=$(date +%s.%N)
  $D/Telegram --root $H/root --day --sample $H/s --size $size --wait 5 --open $id --wait 3 --shot out/$n.png > out/$n.log 2>&1 &
  p=$!
  for i in $(seq $limit); do kill -0 $p 2>/dev/null || break; sleep 1; done
  if kill -0 $p 2>/dev/null; then
    top -H -b -n 1 -p $p | head -20 > out/$n.top; kill -ABRT $p; r=hang
  else r=0; fi
  wait $p; c=$?
  echo "FACT $n $r exit $c $(echo "$(date +%s.%N) - $s" | bc) s"
}
try ui.menu 900x640 100
for id in scene.premium.star scene.premium.diamond; do try $id 200x200 200; try $id 900x640 600; done
