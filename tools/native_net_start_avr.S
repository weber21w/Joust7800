#include <avr/io.h>
#include "native_net_queries_avr.h"
#if WITH_UZENET
/* No request storage survives startup. Share Stop's existing reusable byte;
 * capture it only after the fresh VSYNC sample, then clear it before um_start.
 * Kernel ring initializers and preview reset are inlined exactly as in C. */
.section .text.JoustNet_Start,"ax",@progbits
.global JoustNet_Start
.type JoustNet_Start,@function
JoustNet_Start:
    push r16
    ldi r26,lo8(joust_chat)
    ldi r27,hi8(joust_chat)
    ldi r24,26
1:  st X+,r1
    dec r24
    brne 1b
    lds r24,net+JN_SCORE_FLAGS
    sbrs r24,3
    rjmp .Lstart_reset
    lds r24,joust_network_phase
    cpse r24,r1
    call JoustNet_Stop
.Lstart_reset:
    sts _SFR_MEM_ADDR(UCSR0B),r1
    cbi _SFR_IO_ADDR(DDRA),7
    cbi _SFR_IO_ADDR(PORTA),7
    ldi r26,lo8(net)
    ldi r27,hi8(net)
    ldi r24,JN_PREVIEW           /* Last two bytes are overwritten before any call. */
1:  st X+,r1
    dec r24
    brne 1b
    sts joust_network_frame+1,r1
    sts joust_network_frame,r1
    ldi r24,128
    sts net+JN_PREVIEW+1,r24
    sts net+JN_PREVIEW,r1
    sts uart_rx_tail,r1
    sts uart_rx_head,r1
    sts uart_tx_tail,r1
    sts uart_tx_head,r1
    ldi r24,2
    sts _SFR_MEM_ADDR(UCSR0A),r24
    sts _SFR_MEM_ADDR(UBRR0H),r1
    ldi r24,30
    sts _SFR_MEM_ADDR(UBRR0L),r24
    ldi r24,6
    sts _SFR_MEM_ADDR(UCSR0C),r24
    call GetVsyncCounter
    lds r16,JoustNet_SessionReusable
    sts JoustNet_SessionReusable,r1
    ldi r18,17
    mul r18,r24
    movw r22,r0
    mul r18,r25
    add r23,r0
    clr r1
    ldi r24,lo8(net)
    ldi r25,hi8(net)
    ldi r20,13
    ldi r18,2
    call um_start
    tst r16
    breq .Lstart_connect
    ldi r24,6
    sts net+34,r24
.Lstart_connect:
    ldi r24,1
    sts net+JN_STATUS,r24
    sts joust_network_phase,r24
    pop r16
    ret
.size JoustNet_Start,.-JoustNet_Start
#endif
