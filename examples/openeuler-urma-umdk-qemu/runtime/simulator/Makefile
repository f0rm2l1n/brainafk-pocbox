obj-m += urma_sim.o

KDIR ?= /lib/modules/$(shell uname -r)/build
URMA_SRC ?= $(KDIR)

ccflags-y += -I$(URMA_SRC)/include
ccflags-y += -I$(URMA_SRC)/drivers/ub/urma/ubcore

all:
	$(MAKE) -C $(KDIR) M=$(CURDIR) modules

clean:
	$(MAKE) -C $(KDIR) M=$(CURDIR) clean
