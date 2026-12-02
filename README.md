# kickstart

Script to kickstart nodes on kvm. Script checks to see of it is safe to create the vm, i.e. no conflicting name, it then starts the install process and waits for it to complete before marking it to autostart.

Usage: sudo bash install.sh DIR NODE_PREAMBLE COUNT START_COUNT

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

    install.sh dir node        # creates node1
    install.sh dir ks 2        # creates ks1 ks2

    install.sh dir random 2 4  # creates 2 nodes starting at 4 so we 
                               # get random4 random5

    install.sh dir n 10 10     # creates n10 n11 n12 ... n19

What if ks1, ks2 and ks3 exist and we run  the below?

    install.sh dir ks 5

ks1, ks2 and ks3 get rejected but ks4 and ks5 get prompted for creation.


