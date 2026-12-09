#include <avr/io.h>
#include "native_net_queries_avr.h"
#if WITH_UZENET

.section .text.JoustNet_Pump,"ax",@progbits
.global JoustNet_Pump
.type JoustNet_Pump,@function
JoustNet_Pump:
    lds r24,joust_network_phase
    tst r24
    breq .Lpump_inactive
    cpi r24,JN_ERROR
    breq .Lpump_inactive
    push r14
    push r15
    push r16
    push r17
    push r28
    call JoustNet_Now
    movw r14,r24
    movw r22,r24
    rcall .Lpump_net
    ldi r20,7
    call um_poll
    lds r24,net+JN_SERIAL_PHASE
    cpi r24,JN_UM_FAULT
    brne .Lpump_serial
    rjmp .Lpump_fail
.Lpump_inactive:
    ret
.Lpump_serial:
    subi r24,JN_UM_ENTRY
    cpi r24,2
    brsh .Lpump_begin_rx
    ldi r18,(1<<RXEN0)|(1<<TXEN0)
    sts _SFR_MEM_ADDR(UCSR0B),r18
    tst r24                    /* ENTRY opens UART; READY also queues and retries. */
    breq .Lpump_begin_rx
    lds r24,joust_network_phase
    cpi r24,JN_CONNECT
    brne .Lpump_retry
    rcall .Lpump_idle
    brne .Lpump_retry
    ldi r24,JN_INFO
    ldi r22,JN_OP_SERVICE_INFO
    clr r20
    call JoustNet_Request
.Lpump_retry:
    lds r24,net+JN_SERIAL_PENDING
    tst r24
    breq .Lpump_save_since
    lds r18,net+JN_SERIAL_SINCE
    lds r19,net+JN_SERIAL_SINCE+1
    movw r24,r14
    sub r24,r18
    sbc r25,r19
    cpi r24,250
    cpc r25,r1
    brlo .Lpump_begin_rx
    rcall .Lpump_net
    call um_retry
    tst r24
    breq .Lpump_begin_rx
.Lpump_save_since:
    sts net+JN_SERIAL_SINCE+1,r15
    sts net+JN_SERIAL_SINCE,r14
.Lpump_begin_rx:
    ldi r28,32
.Lpump_receive:
    lds r24,joust_network_phase
    cpi r24,JN_ROOM
    breq .Lpump_rx_exit
    cpi r24,JN_RUN
    breq .Lpump_rx_exit
    dec r28
    brpl .Lpump_rx_byte
.Lpump_rx_exit:
    rjmp .Lpump_after_rx
.Lpump_rx_byte:
    call UartReadChar
    sbrc r25,7
    rjmp .Lpump_after_rx
    mov r22,r24
    rcall .Lpump_net
    call um_byte
    tst r24
    breq .Lpump_receive
    mov r16,r24                 /* reply length */
    lds r24,net
    cpi r24,JN_UM_REPLY
    brne .Lpump_receive
    lds r17,net+2               /* status with out-of-band flag removed */
    andi r17,255-JN_UM_OOB
    lds r24,joust_network_phase
    cpi r24,JN_CHAT_READ
    brne .Lpump_oob
    rcall .Lpump_reply
    call JoustChat_Receive
    ldi r24,JN_NEXT
    sts joust_network_phase,r24
    rjmp .Lpump_receive
.Lpump_oob:
    lds r18,net+2
    sbrs r18,6
    rjmp .Lpump_phase
    lds r18,joust_chat+23
    ori r18,128
    sts joust_chat+23,r18
.Lpump_phase:
    cpi r24,JN_SCORE_CAPS
    brlo .Lpump_setup
    rcall .Lpump_reply
    call JoustNet_ScoreReplyHead
    tst r24
    brne .Lpump_receive
    lds r24,joust_network_phase
    cpi r24,JN_SCORE_ROW
    brne .Lpump_receive
    mov r24,r16
    call JoustNet_ScoreRowReply
    rjmp .Lpump_receive
.Lpump_setup:
    cpi r24,JN_INFO
    breq .Lpump_setup_reply
    cpi r24,JN_FORMAT
    breq .Lpump_setup_reply
    cpi r24,JN_STATUS_LOBBY
    breq .Lpump_setup_reply
    cpi r24,JN_STATUS_INPUT
    breq .Lpump_setup_reply
    cpi r24,JN_NAME0
    breq .Lpump_setup_reply
    cpi r24,JN_NAME1
    brne .Lpump_early
.Lpump_setup_reply:
    rcall .Lpump_reply
    call JoustNet_SetupReply
    tst r24
    breq .Lpump_after_rx
    rjmp .Lpump_receive
.Lpump_early:
    rcall .Lpump_reply
    call JoustNet_EarlyReply
    tst r24
    breq .Lpump_join_entry
    cpi r24,2
    brne .Lpump_early_continue
    rjmp .Lpump_done
.Lpump_early_continue:
    rjmp .Lpump_receive
.Lpump_join_entry:
    lds r24,joust_network_phase
    cpi r24,JN_WAIT
    brne .Lpump_join
    cpi r17,JN_UM_JOINING
    brne .Lpump_join
    mov r24,r16
    ldi r22,lo8(net)
    ldi r23,hi8(net)
    movw r20,r14
    call JoustNet_JoinEntry
    tst r24
    breq .Lpump_join
    cpi r24,2
    breq .Lpump_after_rx
    rjmp .Lpump_receive
.Lpump_join:
    lds r24,joust_network_phase
    subi r24,JN_UPLOAD
    cpi r24,JN_JOIN_COMMIT-JN_UPLOAD+1
    brsh .Lpump_room
    rcall .Lpump_reply
    call JoustNet_JoinReply
    tst r24
    breq .Lpump_after_rx
    rjmp .Lpump_receive
.Lpump_room:
    rcall .Lpump_reply
    call JoustNet_RoomReply
    tst r24
    breq .Lpump_after_rx
    cpi r24,2
    breq .Lpump_done
    rjmp .Lpump_receive

.Lpump_after_rx:
    lds r24,net+JN_SERIAL_PHASE
    cpi r24,JN_UM_FAULT
    breq .Lpump_fail
    /* Leave room for the ISR to enqueue a byte before um_flow changes PA7. */
    call UartUnreadCount
    ldi r22,30
    sub r22,r24
    brsh .Lpump_flow
    clr r22
.Lpump_flow:
    sts net+JN_SERIAL_READY,r1
    rcall .Lpump_net
    call um_flow
    /* RX can queue a fresh request after VSYNC, so resample before aging it. */
    call JoustNet_Now
    movw r14,r24
    lds r18,joust_network_phase
    cpi r18,JN_CONNECT
    breq .Lpump_requests
    cpi r18,JN_WAITING
    breq .Lpump_requests
    cpi r18,JN_ROOM
    breq .Lpump_requests
    cpi r18,JN_STATUS_LOBBY
    breq .Lpump_requests
    cpi r18,JN_POLL
    breq .Lpump_requests
    cpi r18,JN_RUN
    breq .Lpump_requests
    cpi r18,JN_STEP
    breq .Lpump_requests
    cpi r18,JN_SCORE_IDLE
    breq .Lpump_requests
    lds r20,net+JN_STARTED
    lds r21,net+JN_STARTED+1
    sub r24,r20
    sbc r25,r21
    subi r24,lo8(15000)
    sbci r25,hi8(15000)
    brsh .Lpump_timeout
    cpi r18,JN_HASH
    brne .Lpump_requests
    rcall .Lpump_idle
    brne .Lpump_requests
    call JoustNet_HashBatch
.Lpump_requests:
    movw r24,r14
    call JoustNet_ScoreRequests
    call JoustNet_NextRequest
    tst r24
    brne .Lpump_done
    call JoustNet_SetupRequest
    call JoustNet_PollRequests
    call JoustNet_JoinRequest
.Lpump_done:
    pop r28
    pop r17
    pop r16
    pop r15
    pop r14
    ret
.Lpump_timeout:
    ldi r24,254
    sts net+JN_REASON,r24
.Lpump_fail:
    call JoustNet_Fail
    rjmp .Lpump_done
.size JoustNet_Pump,.-JoustNet_Pump

.Lpump_net:
    ldi r24,lo8(net)
    ldi r25,hi8(net)
    ret
.Lpump_reply:
    mov r24,r17
    mov r22,r16
    ldi r20,lo8(net)
    ldi r21,hi8(net)
    ret
.Lpump_idle:
    lds r24,net+JN_SERIAL_PENDING
    lds r25,net+JN_SERIAL_LENGTH
    or r24,r25
    ret
#endif
