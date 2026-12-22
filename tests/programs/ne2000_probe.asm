; Whole-system check of the NE2000 card (P2i Lab): a boot floppy, no DOS and no driver needed. With --ne2000 1 the simulated PC has the card on
; IRQ 3 and a network that sends every frame back, its two addresses exchanged (verilator/main.cpp).
; The card is found by the 'WW' of its PROM, started as a packet driver does, and 40 frames of 60 to 1514 bytes go out and come back: each
; end of sending and each arrival by an interrupt, the whole ring gone round several times, every byte compared.
; Prints NE2000_PROBE_OK, or NE2000_PROBE_FAILED and the step: 1 no card, 2 no interrupt after a frame was sent, 3 none for its return,
; 4 the header, 5 a byte.
bits 16
org 0x7c00
BASE  equ 0x300
PSTART equ 0x46
PSTOP  equ 0x80
TXBUF equ 0x9000
RXBUF equ 0xA000

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7c00
    sti
    cld
    mov ax, 0x0204                      ; the four sectors behind this one
    mov cx, 0x0002
    xor dh, dh
    mov bx, 0x7e00
    int 0x13
    jc start
    jmp main

print:
    lodsb
    test al, al
    jz .end
    mov ah, 0x0e
    xor bx, bx
    int 0x10
    jmp print
.end: ret
ok_text:   db 'NE2000_PROBE_OK', 13, 10, 0
bad_text:  db 'NE2000_PROBE_FAILED step ', 0
times 510-($-$$) db 0
dw 0xaa55

%macro OUTR 2                           ; register, value
    mov dx, BASE + %1
    mov al, %2
    out dx, al
%endmacro

main:
    mov byte [step], 1
    mov dx, BASE + 0x1f                 ; the reset port
    in al, dx
    out dx, al
    mov cx, 20
.settle: in al, 0x80
    loop .settle
    OUTR 0x07, 0xff
    OUTR 0x00, 0x21                     ; page 0, stopped
    OUTR 0x0e, 0x49                     ; words
    OUTR 0x0a, 32                       ; 32 bytes of the PROM, each doubled
    OUTR 0x0b, 0
    OUTR 0x08, 0
    OUTR 0x09, 0
    OUTR 0x00, 0x0a
    mov di, RXBUF
    mov cx, 16
    mov dx, BASE + 0x10
    rep insw
    cmp word [RXBUF + 28], 0x5757       ; 'WW'
    jne failed
    cmp word [RXBUF + 30], 0x5757
    jne failed
    mov si, RXBUF                       ; the address: one byte of each word
    mov di, mac
    mov cx, 6
.mac: lodsw
    stosb
    loop .mac

    mov word [0x0b * 4], isr            ; IRQ 3
    mov word [0x0b * 4 + 2], 0
    in al, 0x21
    and al, 0xf7
    out 0x21, al

    OUTR 0x0a, 0
    OUTR 0x0b, 0
    OUTR 0x0d, 0x02                     ; loopback while it is set up
    OUTR 0x01, PSTART
    OUTR 0x02, PSTOP
    OUTR 0x03, PSTART
    OUTR 0x07, 0xff
    OUTR 0x00, 0x61                     ; page 1
    mov si, mac
    mov dx, BASE + 1
    mov cx, 6
.par: lodsb
    out dx, al
    inc dx
    loop .par
    OUTR 0x07, PSTART + 1
    OUTR 0x00, 0x22                     ; page 0, started
    OUTR 0x0d, 0
    OUTR 0x0c, 0x04                     ; own address and broadcast
    OUTR 0x0f, 0x03                     ; interrupts: received, sent
    mov byte [next], PSTART + 1

    mov word [count], 0
frame:
    ; 60 + (count * 97) % 1455 bytes
    mov ax, [count]
    mov cx, 97
    mul cx
    mov cx, 1455
    div cx
    add dx, 60
    mov [len], dx
    ; destination 02:11:22:33:44:55, source the card, then a pattern
    mov di, TXBUF
    mov si, other
    movsw
    movsw
    movsw
    mov si, mac
    movsw
    movsw
    movsw
    mov cx, [len]
    sub cx, 12
    mov ax, [count]
.fill: stosb
    add al, 7
    loop .fill
    ; into the card's buffer at 4000h
    mov cx, [len]
    inc cx
    and cx, 0xfffe
    mov [half], cx
    shr word [half], 1
    OUTR 0x0a, cl
    OUTR 0x0b, ch
    OUTR 0x08, 0
    OUTR 0x09, 0x40
    OUTR 0x00, 0x12
    mov si, TXBUF
    mov cx, [half]
    mov dx, BASE + 0x10
    rep outsw
    mov ax, [len]
    mov cx, ax
    OUTR 0x04, 0x40
    OUTR 0x05, cl
    OUTR 0x06, ch
    mov ax, [sent]
    mov [was_s], ax
    mov ax, [arrived]
    mov [was_a], ax
    OUTR 0x00, 0x26                     ; go
    mov byte [step], 2
    mov si, sent
    mov di, was_s
    call wait_change
    mov byte [step], 3
    mov si, arrived
    mov di, was_a
    call wait_change

    ; the header and the frame, words over the end of the ring
    mov byte [step], 4
    OUTR 0x0a, 4
    OUTR 0x0b, 0
    OUTR 0x08, 0
    OUTR 0x09, [next]
    OUTR 0x00, 0x0a
    mov di, header
    mov cx, 2
    mov dx, BASE + 0x10
    rep insw
    mov al, [header]
    and al, 0x0f
    cmp al, 1
    jne failed
    mov ax, [len]
    add ax, 4
    cmp ax, [header + 2]
    jne failed
    mov cx, [half]
    shl cx, 1
    OUTR 0x0a, cl
    OUTR 0x0b, ch
    OUTR 0x08, 4
    OUTR 0x09, [next]
    OUTR 0x00, 0x0a
    mov di, RXBUF
    mov cx, [half]
    mov dx, BASE + 0x10
    rep insw
    mov al, [header + 1]                ; the next page; BNRY one behind it
    mov [next], al
    dec al
    cmp al, PSTART
    jae .bn
    mov al, PSTOP - 1
.bn: mov ah, al
    OUTR 0x03, ah
    mov byte [step], 5                  ; the addresses are exchanged, the rest is the same
    mov si, RXBUF
    mov di, mac
    mov cx, 3
    repe cmpsw
    jne failed
    mov di, other
    mov cx, 3
    repe cmpsw
    jne failed
    mov di, TXBUF + 12
    mov cx, [len]
    sub cx, 12
    repe cmpsb
    jne failed
    inc word [count]
    cmp word [count], 40
    jb frame
    mov si, ok_text
    call print
stop: hlt
    jmp stop
failed:
    mov si, bad_text
    call print
    mov al, [step]
    add al, '0'
    mov ah, 0x0e
    int 0x10
    jmp stop

wait_change:                            ; until [SI] is no more [DI]: half a second at most
    mov bx, [0x46c]
.w: mov ax, [si]
    cmp ax, [di]
    jne .end
    mov ax, [0x46c]
    sub ax, bx
    cmp ax, 9
    jb .w
    pop ax
    jmp failed
.end: ret

isr:
    push ax
    push dx
    push ds
    xor ax, ax
    mov ds, ax
    mov dx, BASE + 7
.more: in al, dx                        ; until nothing is told: the line must go down once, the 8259 takes its rising edge
    test al, 3
    jz .eoi
    out dx, al                          ; what is told is taken back
    test al, 2
    jz .rx
    inc word [sent]
.rx: test al, 1
    jz .more
    inc word [arrived]
    jmp .more
.eoi: mov al, 0x20
    out 0x20, al
    pop ds
    pop dx
    pop ax
    iret

align 2
sent:    dw 0
arrived: dw 0
was_s:   dw 0
was_a:   dw 0
count:   dw 0
len:     dw 0
half:    dw 0
step:    db 0
next:    db 0
header:  times 4 db 0
other:   db 0x02, 0x11, 0x22, 0x33, 0x44, 0x55
mac:     times 6 db 0
times 512*5-($-$$) db 0
times 1474560-($-$$) db 0
