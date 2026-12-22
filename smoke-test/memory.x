/* RP2040: 264 KiB of RAM, program in an external flash of 2 MiB.
 *
 * The ROM of the chip loads the first 256 bytes of the flash (BOOT2) and runs
 * them: they switch the flash to its fast mode. The program starts after them.
 * RAM only covers the four striped banks (256 KiB): flip-link needs one block.
 */
MEMORY
{
  BOOT2 : ORIGIN = 0x10000000, LENGTH = 0x100
  FLASH : ORIGIN = 0x10000100, LENGTH = 2048K - 0x100
  RAM   : ORIGIN = 0x20000000, LENGTH = 256K
}

SECTIONS
{
  .boot2 ORIGIN(BOOT2) :
  {
    KEEP(*(.boot2));
  } > BOOT2
} INSERT BEFORE .text;
