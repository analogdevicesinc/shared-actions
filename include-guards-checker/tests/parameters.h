/***************************************************************************//**
 *   @file   parameters.h
 *   @brief  Definitions specific to STM32 platform used by ad5460 project.
 *   @author Antoniu Miclaus (antoniu.miclaus@analog.com)
 *           Lewluu (iuliuantoniu@gmail.com)
********************************************************************************
 * Copyright (c) 2026 Analog Devices, Inc.
 *
 * SPDX-License-Identifier: BSD-3-Clause
*******************************************************************************/
// #ifndef __PARAMETERS_H__
// #define __PARAMETERS_H__

#include "stm32_irq.h"
#include "stm32_spi.h"
#include "stm32_uart.h"
#include "stm32_uart_stdio.h"
#include "no_os_uart.h"

extern UART_HandleTypeDef huart5;

#ifdef IIO_SUPPORT
#define INTC_DEVICE_ID  0
#define IIO_APP_HUART   (&huart5)
#endif
#define UART_IRQ_ID     UART5_IRQn

extern struct stm32_uart_init_param	ad5460_uart_extra_ip;
extern struct stm32_spi_init_param	ad5460_spi_extra;

// #endif /* __PARAMETERS_H__ */
