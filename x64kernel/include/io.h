//
// Created by ziya on 2023/3/7.
//

#ifndef ZIYA_OS_X64_IO_H
#define ZIYA_OS_X64_IO_H

char in_byte(int port);
short in_word(int port);

void out_byte(int port, int v);
void out_word(int port, int v);

#endif //ZIYA_OS_X64_IO_H
