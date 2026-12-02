#!/bin/bash

function usage(){

  echo "Usage: $0 DIR NODE_PREAMBLE COUNT START_COUNT

  DIR: configuration file directory
    - ks.cfg
        read as a complete kickstart config file
    - vm.cfg
      * required
      - os_variant
      - path [ disk path ]
      - iso [ for installer ]
      * optional 
      - ram [2GiB]
      - vcpus  [2]
      - size [20GiB] 
      - network [default]
      - graphics [none]        
        
  NODE_PREAMBLE: node prefix, i.e node, ansible, kickstarted
  COUNT: number of nodes to make
  START_COUNT: start at this number

  Examples: 
    $0 dir node        # creates node1
    $0 dir ks 2        # creates ks1 ks2
    $0 dir ansible 2 4 # creates ansible4 ansible5
    $0 dir n 10 10     # creates n10 n11 n12 ... n19
  "

}

function queue(){

  local DIR=$1
  local NODE=$2
  local COUNT=$3
  local START=$4
  
  QUEUE=""
  REJECT=""

  # adjust count to account for start
  COUNT=$(($START+$COUNT))

  # validate no vm overlap, reject those that do 
  while [ $START -lt $COUNT ]; do

    ! validate_vm "$NODE$START" && \
      QUEUE="$QUEUE$NODE$START " || \
      REJECT="$REJECT$NODE$START "

    START=$(($START+1))

  done

  [ "$QUEUE" == "" ] && echo "Queue is empty" || echo "Validated $QUEUE"
  [ "$REJECT" != "" ] && echo "----- REJECTED $REJECT -----"
 
  process "$DIR" "$QUEUE" "$REJECT"

}

function validate_vm(){

  local n=$1
  echo "Validating $n"
  return $(virsh dominfo $n 2>/dev/null > /dev/null)
  #return $?

}

function process(){

  local DIR=$1
  local QUEUE=$2
  local REJECT=$3

  echo "Process $DIR $QUEUE"

  if [ "$QUEUE" != "" ]; then

    REPLY=""
    while [ "$REPLY" == "" ];
    do
      read -p "Create $QUEUE? [y/n] "

      [ "$REPLY" != "y" ] && [ "$REPLY" != "n" ] && \
      echo "Incorrect choice, enter y or n" && \
      REPLY=""      
    done

    [ "$REPLY" != "y" ] && echo "Aborted" && exit 1;

    for Q in $QUEUE; do
      kickstart "$DIR" "$Q"
    done

    # wait for the installation to complete
    await "$QUEUE"

  else

    # if only rejects validate they are installed
    await "$REJECT"

  fi

}

function kickstart(){

  local DIR=$1
  local N=$2

  # check to see if node exists, quietly! 
  # we do not want to panic people unnecessarily
  # catch here is that if new node does not exist virsh shows an error :-) 
  # use that error as a check without showing the error
  # although we did previously test to get to this point lets be doubly sure

  $(virsh dominfo $N 2>/dev/null > /dev/null) && \
    echo "PANIC: Requested Node $N exists" && \
    exit 1

  [ ! -f "$DIR/ks.cfg" ] && echo "ks.cfg error" && exit 1;
  
  # set up the kickstart node.cfg file
  cat $DIR/ks.cfg | sed "s/NODE/$N/" > /tmp/$N.cfg

  install_node "$DIR" "$N"

}

function install_node(){

  local DIR="$1"
  local NODE="$2"

  [ ! -f "$DIR/vm.cfg" ] && echo "vm.cfg error" && exit 1;

  #import the variables
  . $DIR/vm.cfg
  # declare $(<$DIR/vm.cfg) can't have comments

  # validate
  [ -z $ram ]      && echo "Setting ram to default:2048"        && ram=2048
  [ -z $vcpus ]    && echo "Setting vcpus to default:2"         && vcpus=2
  [ -z $graphics ] && echo "Setting graphics to default:none"   && graphics=none
  [ -z $size ]     && echo "Setting size to default:20"         && size=20
  [ -z $network ]  && echo "Setting network to default:default" && network=default

  [ -z $path ] && echo "FATAL: path not set" && exit 1;
  [ -z $iso ] && echo "FATAL: iso not set" && exit 1;
  [ -z $os_variant ] && echo "FATAL: os_variant not set" && exit 1;

  # and if we are here we check the path
  path=$(echo $path | sed "s/NODE/$NODE/")

  # launch to a new terminal otherwise we 
  virt-install --name $NODE \
    --ram $ram \
    --vcpus $vcpus \
    --disk path=$path,size=$size \
    --os-variant $os_variant \
    --network network=$network \
    --graphics $graphics \
    --console pty,target_type=serial \
    --location $iso \
    --initrd-inject /tmp/$NODE.cfg \
    --extra-args "inst.ks=file:/$NODE.cfg" \
    --extra-args "console=ttyS0,115200" \
    --noautoconsole \
    --wait -1 < /dev/null > "/tmp/virt-install-${NODE}.log" 2>&1 &

  echo "Initialsed installation of $NODE with kickstart script"

}

function await(){

  local QUE="$1"

  while [ "$QUE" != "" ]; do

    for Q in $QUE; do
      if [ $(ps ax | grep -c "virt-install --name $Q") -eq 1 ]; then
        echo "Installation completed setting autostart for $Q"
        virsh autostart $Q
        #and remove Q from QUE
        QUE=${QUE//$Q /}
      fi
    done

    if [ "$QUE" != "" ]; then 
      c=10
      while ((c--)); do
        printf "Installation in progress for $QUE, next check in %d" "$c"
        sleep 1;
        printf "\r%b" "\033[2K"
      done
    fi

  done

  echo "Installations completed"

}

function processed_time(){

  local p=$1
  #and we deduct from p so keep original
  local o=$p

  [ $p -gt 3600 ] && h=$((p/3600)) || h=0
  p=$((p%3600))

  [ $p -gt 60 ] && m=$((p/60)) || m=0
  s=$((p%60))
  
  if [ $o -gt 3600 ]; then
    printf "Completed in %s hrs %s mins %s secs" $h $m $s
  else if [ $o -gt 60 ]; then
    printf "Completed in %s mins & %s secs" $m $s
  else 
    printf "Completed in %s secs" $s
  fi fi
  
}


[ $EUID != 0 ] && echo "Root required!" && exit 1

# validate input
[ -z $1 ] && usage && exit 1
[ "$1" == "" ] && usage && exit 1
[ "$2" == "" ] && usage && exit 1

d=$1
n=$2

[[ ! -z $3 ]] && c=$3 || c=1
[[ ! -z $4 ]] && s=$4 || s=1

queue $d $n $c $s

processed $SECONDS

