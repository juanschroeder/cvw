//////////////////////////////////////////////////////////////////////
////                                                              ////
////  sdModel.v                                                   ////
////                                                              ////
////  This file is part of the SD Card IP core project            ////
////  http://www.opencores.org/                                   ////
////  ?do=project&who=sdcard_mass_storage_controller              ////
////                                                              ////
////  Author(s):                                                  ////
////      - Adam Edvardsson (adam.edvardsson@orsoc.se)            ////
////                                                              ////
//////////////////////////////////////////////////////////////////////
////                                                              ////
//// Copyright (C) 2009 Authors                                   ////
////                                                              ////
//// This source file may be used and distributed without         ////
//// restriction provided that this copyright statement is not    ////
//// removed from the file and that any derivative work contains  ////
//// the original copyright notice and the associated disclaimer. ////
////                                                              ////
//// This source file is free software; you can redistribute it   ////
//// and/or modify it under the terms of the GNU Lesser General   ////
//// Public License as published by the Free Software Foundation; ////
//// either version 2.1 of the License, or (at your option) any   ////
//// later version.                                               ////
////                                                              ////
//// This source is distributed in the hope that it will be       ////
//// useful, but WITHOUT ANY WARRANTY; without even the implied   ////
//// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR      ////
//// PURPOSE.  See the GNU Lesser General Public License for more ////
//// details.                                                     ////
////                                                              ////
//// You should have received a copy of the GNU Lesser General    ////
//// Public License along with this source; if not, download it   ////
//// from http://www.opencores.org/lgpl.shtml                     ////
////                                                              ////
//////////////////////////////////////////////////////////////////////

// You can define SD_MODEL_INITIALIZED which will make the card selected with RCA 1

`define CRC_OFF 19
`define BIT_CRC_CYCLE 16

`define tIH 0 //Input hold time
`define DLY_TO_OUTP 0

`define MEMBANK_SIZE 67108864 // 64 MiB per bank
`define TIME_BUSY 63

`define PRG 7   // 111
`define RCV 6   // 110
`define DATAS 5 // 101
`define TRAN 4  // 100
module sdModel (
    input sdClk,
    inout tri cmd,
    inout tri [3:0] dat
);

  reg oeCmd;
  reg oeDat;
  reg cmdOut;
  reg [3:0] datOut;
  reg [10:0] transf_cnt;

  reg [5:0] lastCMD;
  reg cardIdentificationState;
  reg CardTransferActive;
  reg [2:0] BusWidth;

  assign cmd = oeCmd ? cmdOut : 1'bz;
  assign dat = oeDat ? datOut : 4'bz;

  reg InbuffStatus;
  reg [31:0] BlockAddr;
  reg [7:0] Inbuff[0:511];
  // Keep banks below Verilator's maximum unpacked-array width.
  reg [7:0] FLASHmem0[0:(`MEMBANK_SIZE - 1)];
  reg [7:0] FLASHmem1[0:(`MEMBANK_SIZE - 1)];
  reg [7:0] FLASHmem2[0:(`MEMBANK_SIZE - 1)];
  reg [7:0] FLASHmem3[0:(`MEMBANK_SIZE - 1)];

  reg [46:0] inCmd;
  reg [5:0] cmdRead;
  reg [7:0] cmdWrite;
  reg crcIn;
  reg crcEn;
  reg crcRst;
  reg [31:0] CardStatus;
  reg [15:0] RCA;
  reg [31:0] OCR;
  reg [120:0] CID;
  reg [120:0] CSD;
  reg [7:0][7:0] SCR;
  reg Busy;  //0 when busy
  wire [6:0] crcOut;
  reg [4:0] crc_c;

  reg [10:0] blockSize;
  reg [11:0] bitBlockRec;
  reg [11:0] bitBlock;
  reg doingACMD51;
  reg doingACMD13;

  // Number of data bit-times/nibble-times before CRC.
  //
  // ACMD51/SCR is 8 bytes. In 1-bit mode this needs 64 clocks on DAT0;
  // in 4-bit mode it needs 16 clocks.
  //
  // ACMD13/SD_STATUS is 64 bytes. U-Boot requests it after ACMD6, normally
  // in 4-bit mode, but keep the 1-bit count correct too.
  assign bitBlockRec = doingACMD51 ? ((BusWidth == 3'd4) ? 12'd16  : 12'd64)  :
                       doingACMD13 ? ((BusWidth == 3'd4) ? 12'd128 : 12'd512) :
                                     blockSize * 2;
  assign bitBlock = bitBlockRec + `CRC_OFF + 1;

  function [7:0] read_data_byte;
    input integer idx;
    begin
      if (doingACMD51) begin
        read_data_byte = SCR[idx[2:0]];
      end else if (doingACMD13) begin
        // Minimal fake SD_STATUS block: 64 bytes of zeros.
        // This lets the host complete the ACMD13 data phase; CRC is generated
        // normally by the existing data transmit path.
        read_data_byte = 8'h00;
      end else begin
        case ((BlockAddr + idx) >> 26)
          0: read_data_byte = FLASHmem0[(BlockAddr + idx) & (`MEMBANK_SIZE - 1)];
          1: read_data_byte = FLASHmem1[(BlockAddr + idx) & (`MEMBANK_SIZE - 1)];
          2: read_data_byte = FLASHmem2[(BlockAddr + idx) & (`MEMBANK_SIZE - 1)];
          3: read_data_byte = FLASHmem3[(BlockAddr + idx) & (`MEMBANK_SIZE - 1)];
          default: read_data_byte = 8'h00;
        endcase
      end
    end
  endfunction

  task write_flash_byte;
    input [31:0] addr;
    input [7:0] data;
    begin
      case (addr >> 26)
        0: FLASHmem0[addr & (`MEMBANK_SIZE - 1)] <= data;
        1: FLASHmem1[addr & (`MEMBANK_SIZE - 1)] <= data;
        2: FLASHmem2[addr & (`MEMBANK_SIZE - 1)] <= data;
        3: FLASHmem3[addr & (`MEMBANK_SIZE - 1)] <= data;
      endcase
    end
  endtask


  function read_data_bit;
    input integer idx;
    input [2:0] bit_idx;
    reg [7:0] tmp;
    begin
      tmp = read_data_byte(idx);
      read_data_bit = tmp[bit_idx];
    end
  endfunction

  function [3:0] read_data_nibble;
    input integer idx;
    input hi;
    reg [7:0] tmp;
    begin
      tmp = read_data_byte(idx);
      if (hi) read_data_nibble = tmp[7:4];
      else    read_data_nibble = tmp[3:0];
    end
  endfunction


  reg [3:0] CurrentState;
  reg [3:0] DataCurrentState;
`ifdef SD_MODEL_INITIALIZED
  // `define STATUSSTART (32'h0 | (`TRAN << 9) | (1 << 8))
  `define STATUSSTART (32'h0 | (`TRAN << 9))
  `define RCASTART 16'h0001
`else
  `define STATUSSTART 32'h0
  `define RCASTART 16'h2000
`endif
  `define OCRSTART 32'h40ff8000 //high capacity card, support 2.7-3.6V
  `define CIDSTART 120'h1b534d534d49202010025166450082  //Just some random data not really usefull anyway
  // CSD v2 metadata returned by CMD9.  The command advertises
  // block-read and block-write support so Linux does not force mmcblk read-only;
  // READ_BL_LEN remains 9 for 512-byte blocks.  C_SIZE=0x1ff reports 256 MiB,
  // matching the backing store.
  `define CSDSTART 120'h400000321159000001ff0000000000
  // SCR metadata returned by ACMD51. Linux (and the standard?) requires SD cards to advertise both
  // 1-bit and 4-bit bus-width support in the SCR bus-width nibble.
  `define SCRSTART 64'h0000000000000500

  `define outDelay 4

  reg [2:0] outDelayCnt;
  reg [9:0] flash_write_cnt;
  reg [8:0] flash_blockwrite_cnt;

  parameter okcrctoken = 4'b0101;
  parameter invalidcrctoken = 4'b1111;

`ifdef SYSTEMVERILOG
  typedef enum logic [1:0] {
    IDLE,
    READ_CMD,
    ANALYZE_CMD,
    SEND_CMD
  } state_e;
  state_e state;
  state_e next_state;

  typedef enum logic [2:0] {
    DATA_IDLE,
    READ_WAITS,
    READ_DATA,
    WRITE_FLASH,
    WRITE_DATA
  } data_state_e;
  data_state_e dataState;
  data_state_e next_datastate;
`else
  parameter SIZE = 10;
  parameter
    IDLE        = 10'b0000_0000_01,
    READ_CMD    = 10'b0000_0000_10,
    ANALYZE_CMD = 10'b0000_0001_00,
    SEND_CMD    = 10'b0000_0010_00;
  reg [SIZE-1:0] state;
  reg [SIZE-1:0] next_state;

  parameter
    DATA_IDLE   = 10'b0000_0000_01,
    READ_WAITS  = 10'b0000_0000_10,
    READ_DATA   = 10'b0000_0001_00,
    WRITE_FLASH = 10'b0000_0010_00,
    WRITE_DATA  = 10'b0000_0100_00;
  reg [SIZE-1:0] dataState;
  reg [SIZE-1:0] next_datastate;
`endif

  reg ValidCmd;
  reg inValidCmd;

  reg [7:0] response_S;
  reg [135:0] response_CMD;
  integer responseType;

  reg [9:0] block_cnt;
  reg wptr;
  reg crc_ok;
  reg [3:0] last_din;

  reg crcDat_rst;
  reg mult_read;
  reg mult_write;
  reg crcDat_en;
  reg [3:0] crcDat_in;
  wire [15:0] crcDat_out[3:0];

  genvar i;
  generate
    for (i = 0; i < 4; i = i + 1) begin : CRC_16_gen
      sd_crc_16 CRC_16_i (
          crcDat_in[i],
          crcDat_en,
          sdClk,
          crcDat_rst,
          crcDat_out[i]
      );
    end
  endgenerate
  sd_crc_7 crc_7 (
      crcIn,
      crcEn,
      sdClk,
      crcRst,
      crcOut
  );

  reg stop;

  reg appendCrc;
  reg [5:0] startUppCnt;

  reg q_start_bit;
  //Card initinCMd
  integer sd_image_fd;
  integer sd_image_bytes;
  reg [1023:0] sd_image_path;

  initial begin
    if (!$value$plusargs("SD_IMAGE=%s", sd_image_path)) begin
      sd_image_path = "addins/cvwsoc/sdhci/image/imagesd.bin";
    end

    sd_image_fd = $fopen(sd_image_path, "rb");
    if (sd_image_fd == 0) begin
      $fatal(1, "sdModel: failed to open SD image '%0s'", sd_image_path);
    end

    sd_image_bytes = $fread(FLASHmem0, sd_image_fd);
    sd_image_bytes = sd_image_bytes + $fread(FLASHmem1, sd_image_fd);
    sd_image_bytes = sd_image_bytes + $fread(FLASHmem2, sd_image_fd);
    sd_image_bytes = sd_image_bytes + $fread(FLASHmem3, sd_image_fd);
    $fclose(sd_image_fd);
    $display("sdModel: loaded %0d bytes from '%0s'", sd_image_bytes, sd_image_path);
  end

  //integer k;
  //initial begin
  //	$display("Contents of Mem after reading data file:");
  //	for (k=0; k<512; k=k+1) $display("%d:%h",k,FLASHmem[k]);
  //end
  reg qCmd;
  reg [2:0] crcCnt;

  reg add_wrong_cmd_crc;
  reg add_wrong_cmd_indx;
  reg add_wrong_data_crc;

  initial begin
    add_wrong_data_crc <= 0;
    add_wrong_cmd_indx <= 0;
    add_wrong_cmd_crc <= 0;
    stop <= 1;
    cardIdentificationState <= 1;
    state <= IDLE;
    dataState <= DATA_IDLE;
    Busy <= 0;
    oeCmd <= 0;
    crcCnt <= 0;
`ifdef SD_MODEL_INITIALIZED
    CardTransferActive <= 1;
`else
    CardTransferActive <= 0;
`endif
    qCmd <= 1;
    oeDat <= 0;
    cmdOut <= 0;
    cmdWrite <= 0;
    InbuffStatus <= 0;
    datOut <= 0;
    inCmd <= 0;
    BusWidth <= 1;
    responseType = 0;
    mult_read = 0;
    mult_write = 0;
    doingACMD51 = 0;
    doingACMD13 = 0;
    crcIn <= 0;
    response_S <= 0;
    crcEn <= 0;
    crcRst <= 0;
    cmdRead <= 0;
    ValidCmd <= 0;
    inValidCmd = 0;
    appendCrc <= 0;
    RCA <= `RCASTART;
    OCR <= `OCRSTART;
    CardStatus <= `STATUSSTART;
    CID <= `CIDSTART;
    CSD <= `CSDSTART;
    SCR <= `SCRSTART;
    response_CMD <= 0;
    outDelayCnt <= 0;
    crcDat_rst <= 1;
    crcDat_en <= 0;
    crcDat_in <= 0;
    transf_cnt <= 0;
    BlockAddr <= 0;
    blockSize <= 11'd512;
    block_cnt <= 0;
    wptr <= 0;
    transf_cnt <= 0;
    crcDat_rst <= 1;
    crcDat_en <= 0;
    crcDat_in <= 0;
    flash_write_cnt <= 0;
    startUppCnt <= 0;
    flash_blockwrite_cnt <= 0;
  end

  //CARD logic

  always @ (state or cmd or cmdRead or ValidCmd or inValidCmd or cmdWrite or outDelayCnt)
  begin : FSM_COMBO
    next_state = IDLE;
    case (state)
      IDLE: begin
        if (!cmd) next_state = READ_CMD;
        else next_state = IDLE;
      end
      READ_CMD: begin
        if (cmdRead >= 46) next_state = ANALYZE_CMD;
        else next_state = READ_CMD;
      end
      ANALYZE_CMD: begin
        if ((ValidCmd) && (outDelayCnt >= `outDelay)) next_state = SEND_CMD;
        else if (inValidCmd) next_state = IDLE;
        else next_state = ANALYZE_CMD;
      end
      SEND_CMD: begin
        if (cmdWrite >= response_S) next_state = IDLE;
        else next_state = SEND_CMD;

      end

    endcase
  end

  always @ (dataState or CardStatus or crc_c or flash_write_cnt or dat[0] or stop or transf_cnt)
  begin : FSM_COMBODAT
    next_datastate = DATA_IDLE;
    case (dataState)
      DATA_IDLE: begin
        if ((CardStatus[12:9] == `RCV) || (mult_write == 1'b1)) next_datastate = READ_WAITS;
        else if ((CardStatus[12:9] == `DATAS) || (mult_read == 1'b1)) next_datastate = WRITE_DATA;
        else next_datastate = DATA_IDLE;
      end

      READ_WAITS: begin
        if (dat[0] == 1'b0) next_datastate = READ_DATA;
        else if (stop == 1'b0) next_datastate = READ_WAITS;
        else next_datastate = DATA_IDLE;
      end

      READ_DATA: begin
        if (crc_c == 0) next_datastate = WRITE_FLASH;
        else begin
          if (stop == 1'b0) next_datastate = READ_DATA;
          else next_datastate = DATA_IDLE;
        end

      end
      WRITE_FLASH: begin
        if (flash_write_cnt > 265) next_datastate = DATA_IDLE;
        else next_datastate = WRITE_FLASH;
      end

      WRITE_DATA: begin
        if (transf_cnt >= bitBlock) next_datastate = DATA_IDLE;
        else begin
          if (stop == 1'b0) next_datastate = WRITE_DATA;
          else next_datastate = DATA_IDLE;
        end
      end

    endcase
  end

  always @(posedge sdClk) begin
    q_start_bit <= dat[0];
  end

  always @(posedge sdClk) begin : FSM_SEQ
    state <= next_state;
  end

  always @(posedge sdClk) begin : FSM_SEQDAT
    dataState <= next_datastate;
    // Keep the short transfer length until the data FSM has fully exited.
    // Clearing these during the CRC trailer changes bitBlock mid-transfer.
    if (dataState == WRITE_DATA && next_datastate == DATA_IDLE) begin
      doingACMD51 <= 0;
      doingACMD13 <= 0;
    end
  end

  always @(posedge sdClk) begin
    if (CardTransferActive) begin
      if (InbuffStatus == 0)  //empty
        CardStatus[8] <= 1;
      else CardStatus[8] <= 0;
    end else CardStatus[8] <= 1;

    startUppCnt <= startUppCnt + 1;
    OCR[31] <= Busy; //Used to be wrong
    if (startUppCnt == `TIME_BUSY) Busy <= 1;
  end

  always @(posedge sdClk) begin
    qCmd <= cmd;
  end

  //read data and cmd on rising edge
  always @(posedge sdClk) begin
    case (state)
      IDLE: begin
        //mult_write <= 0;
        //mult_read <=0;
        crcIn <= 0;
        crcEn <= 0;
        crcRst <= 1;
        oeCmd <= 0;
        stop <= 0;
        cmdRead <= 0;
        appendCrc <= 0;
        ValidCmd <= 0;
        inValidCmd = 0;
        cmdWrite <= 0;
        crcCnt <= 0;
        response_CMD <= 0;
        response_S <= 0;
        outDelayCnt <= 0;
        responseType = 0;
      end
      READ_CMD: begin  //read cmd
        crcEn <= 1;
        crcRst <= 0;
        crcIn <= #`tIH qCmd;
        inCmd[47-cmdRead] <= #`tIH qCmd;
        cmdRead <= #1 cmdRead + 1;
        if (cmdRead >= 40) crcEn <= 0;
      end

      ANALYZE_CMD: begin  //check for valid cmd
        //Wrong CRC go idle
        if (inCmd[46] == 0) //direction bit wrong
          inValidCmd = 1;
        else if (inCmd[7:1] != crcOut) begin
          inValidCmd = 1;
          $fdisplay(sdModel_file_desc, "**sd_Model Commando CRC Error");
          $display(sdModel_file_desc, "**sd_Model Commando CRC Error");
        end else if (qCmd != 1) begin  //stop
          inValidCmd = 1;
          $fdisplay(sdModel_file_desc, "**sd_Model Commando No Stop Bit Error");
          $display(sdModel_file_desc, "**sd_Model Commando No Stop Bit Error");
        end else begin
          if (outDelayCnt == 0) CardStatus[3] <= 0;
          case (inCmd[45:40])
            0:  response_S <= 0;
            2:  response_S <= 136;
            3:  response_S <= 48;
            7:  response_S <= 48;
            9:  response_S <= 136;
            12: response_S <= 48;
            13: response_S <= 48;
            14: response_S <= 0;
            16: response_S <= 48;
            17: response_S <= 48;
            18: response_S <= 48;
            24: response_S <= 48;
            25: response_S <= 48;
            33: response_S <= 48;
            55: response_S <= 48;
            41: response_S <= 48;
            51: response_S <= 48;
          endcase
          case (inCmd[45:40])
            0: begin
              response_CMD <= 0;
              cardIdentificationState <= 1;
              ResetCard;
            end
            2: begin
              if (lastCMD != 41 && outDelayCnt == 0) begin
                $fdisplay(sdModel_file_desc,
                          "**Error in sequnce, ACMD 41 should precede 2 in Startup state");
                //$display(sdModel_file_desc, "**Error in sequnce, ACMD 41 should precede 2 in Startup state") ;
                CardStatus[3] <= 1;
              end
              response_CMD[127:8] <= CID;
              appendCrc <= 0;
              responseType = 2;
              CardStatus[12:9] <= 2;
            end
            3: begin
              if (lastCMD != 2 && outDelayCnt == 0) begin
                $fdisplay(sdModel_file_desc,
                          "**Error in sequnce, CMD 2 should precede 3 in Startup state");
                //$display(sdModel_file_desc, "**Error in sequnce, CMD 2 should precede 3 in Startup state") ;
                CardStatus[3] <= 1;
              end
              response_CMD[127:112] <= RCA[15:0];
              response_CMD[111:96] <= CardStatus[15:0];
              appendCrc <= 1;
              CardStatus[12:9] <= 3;
              cardIdentificationState <= 0;
            end
            6: begin
              if (lastCMD == 55 && outDelayCnt == 0) begin
                if (inCmd[9:8] == 2'b10) begin
                  BusWidth <= 4;
                  $display(sdModel_file_desc, "**BUS WIDTH 4 ");
                end else BusWidth <= 1;

                response_S <= 48;
                response_CMD[127:96] <= CardStatus;
              end else if (outDelayCnt == 0) begin
                response_CMD <= 0;
                response_S   <= 0;
                $fdisplay(sdModel_file_desc, "**Error Invalid CMD, %h", inCmd[45:40]);
                //  $display(sdModel_file_desc, "**Error Invalid CMD, %h",inCmd[45:40]) ;
              end
            end
            7: begin
              if (outDelayCnt == 0) begin
                if (inCmd[39:24] == RCA[15:0]) begin
                  CardTransferActive <= 1;
                  response_CMD[127:96] <= CardStatus;
                  CardStatus[12:9] <= `TRAN;
                end else begin
                  CardTransferActive <= 0;
                  response_CMD[127:96] <= CardStatus;
                  CardStatus[12:9] <= 3;
                end
              end
            end
            8: begin
              if (inCmd[19:16] != 4'b0001) begin  //voltage not 2.7-3.6V
                response_S = 0;  //no response if unssuported voltage range
                $fdisplay(sdModel_file_desc, "**Error CMD8: unsupported voltage range %h",
                          inCmd[19:16]);
              end else begin
                response_S = 48;
                response_CMD[103:96]  <= inCmd[15:8];  //echo check pattern
                response_CMD[107:104] <= 4'b0001;  //voltage accepted
              end
            end

            9: begin
              response_CMD[127:8] <= CSD;
              appendCrc <= 0;
              CardStatus[12:9] <= 2;
            end

            12: begin
              response_CMD[127:96] <= CardStatus;
              stop <= 1;
              mult_write <= 0;
              mult_read <= 0;
              doingACMD51 <= 0;
              doingACMD13 <= 0;
              CardStatus[12:9] <= `TRAN;
            end

            13: begin
              response_CMD[127:96] <= CardStatus;
              if (lastCMD == 55 && outDelayCnt == 0) begin
                // ACMD13 = SD_STATUS. It has an R1 response followed by a
                // 64-byte data block. The original model only returned R1,
                // which leaves an SDHCI host waiting forever for data.
                doingACMD13 <= 1;
                CardStatus[12:9] <= `DATAS;
              end
            end

            16: begin
              response_CMD[127:96] <= CardStatus;
              if (CardTransferActive) begin
                blockSize <= inCmd[39:8];
              end
            end

            17: begin
              if (outDelayCnt == 0) begin
                if (CardStatus[12:9] == `TRAN) begin  //If card is in transferstate
                  CardStatus[12:9] <= `DATAS;  //Put card in data state
                  response_CMD[127:96] <= CardStatus;
                  // SDHC/block-addressed card: CMD17 arg is block number, not byte address.
                  BlockAddr = (inCmd[39:8] << 9);
                  if (BlockAddr % 512 != 0) $display("**Block Misalign Error");
                end else begin
                  response_S <= 0;
                  response_CMD[127:96] <= 0;
                end
              end

            end

            18: begin
              if (outDelayCnt == 0) begin
                if (CardStatus[12:9] == `TRAN) begin  //If card is in transferstate
                  CardStatus[12:9] <= `DATAS;  //Put card in data state
                  response_CMD[127:96] <= CardStatus;
                  mult_read <= 1;
                  // SDHC/block-addressed card: CMD18 arg is block number, not byte address.
                  BlockAddr = (inCmd[39:8] << 9);
                  if (BlockAddr % 512 != 0) $display("**Block Misalign Error");
                end else begin
                  response_S <= 0;
                  response_CMD[127:96] <= 0;

                end
              end

            end

            24: begin
              if (outDelayCnt == 0) begin
                if (CardStatus[12:9] == `TRAN) begin  //If card is in transferstate
                  if (CardStatus[8]) begin  //If Free write buffer
                    CardStatus[12:9] <= `RCV;  //Put card in Rcv state
                    response_CMD[127:96] <= CardStatus;
                    // SDHC/block-addressed card: CMD24 arg is block number, not byte address.
                    BlockAddr = (inCmd[39:8] << 9);
                    if (BlockAddr % 512 != 0) $display("**Block Misalign Error");
                  end else begin
                    response_CMD[127:96] <= CardStatus;
                    $fdisplay(sdModel_file_desc,
                              "**Error Try to blockwrite when No Free Writebuffer");
                    $display("**Error Try to blockwrite when No Free Writebuffer");
                  end
                end else begin
                  response_S <= 0;
                  response_CMD[127:96] <= 0;
                end
              end
            end
            25: begin
              if (outDelayCnt == 0) begin
                if (CardStatus[12:9] == `TRAN) begin  //If card is in transferstate
                  if (CardStatus[8]) begin  //If Free write buffer
                    CardStatus[12:9] <= `RCV;  //Put card in Rcv state
                    response_CMD[127:96] <= CardStatus;
                    // SDHC/block-addressed card: CMD25 arg is block number, not byte address.
                    BlockAddr = (inCmd[39:8] << 9);
                    mult_write <= 1;
                    if (BlockAddr % 512 != 0) $display("**Block Misalign Error");
                  end else begin
                    response_CMD[127:96] <= CardStatus;
                    $fdisplay(sdModel_file_desc,
                              "**Error Try to blockwrite when No Free Writebuffer");
                    $display("**Error Try to blockwrite when No Free Writebuffer");
                  end
                end else begin
                  response_S <= 0;
                  response_CMD[127:96] <= 0;
                end
              end
            end

            33: response_CMD[127:96] <= 48;
            55: begin
              response_CMD[127:96] <= CardStatus;
              CardStatus[5]        <= 1;  //Next CMD is AP specific CMD
              appendCrc            <= 1;
            end
            41: begin
              if (cardIdentificationState) begin
                if (lastCMD != 55 && outDelayCnt == 0) begin
                  $fdisplay(sdModel_file_desc,
                            "**Error in sequnce, CMD 55 should precede 41 in Startup state");
                  $display("**Error in sequnce, CMD 55 should precede 41 in Startup state");
                  CardStatus[3] <= 1;
                end else begin
                  responseType = 3;
                  response_CMD[127:96] <= OCR;
                  appendCrc <= 0;
                  CardStatus[5] <= 0;
                  if (Busy == 1) CardStatus[12:9] <= 1;
                end
              end
            end

            51: begin
              if (lastCMD != 55 && outDelayCnt==0) begin
                $fdisplay(sdModel_file_desc, "**Error in sequnce, CMD 55 should precede 51") ;
                $display( "**Error in sequnce, CMD 55 should precede 51") ;
                CardStatus[3]<=1;
              end else begin
                doingACMD51 <= 1;
                CardStatus[12:9] <= `DATAS;  //Put card in data state
                response_CMD[127:96] <= CardStatus;
              end
            end
          endcase
          ValidCmd <= 1;
          crcIn <= 0;

          outDelayCnt <= outDelayCnt + 1;
          if (outDelayCnt == `outDelay) crcRst <= 1;
          oeCmd <= 1;
          cmdOut <= 1;
          response_CMD[135:134] <= 0;

          if (responseType != 3 && responseType != 2)
            if (!add_wrong_cmd_indx) response_CMD[133:128] <= inCmd[45:40];
            else response_CMD[133:128] <= 0;
          else response_CMD[133:128] <= 6'b111111;

          lastCMD <= inCmd[45:40];
        end
      end

    endcase
  end

  always @(negedge sdClk) begin
    case (state)

      SEND_CMD: begin
        crcRst <= 0;
        crcEn <= 1;
        cmdWrite <= cmdWrite + 1;
        if (response_S != 0) cmdOut <= 0;
        else cmdOut <= 1;

        if ((cmdWrite > 0) && (cmdWrite < response_S - 8)) begin
          cmdOut <= response_CMD[135-cmdWrite];
          crcIn  <= response_CMD[134-cmdWrite];
          if (response_S == 136) crcEn <= (cmdWrite >= 7);
          if (cmdWrite >= response_S - 9) crcEn <= 0;
        end else if (cmdWrite != 0) begin
          crcEn <= 0;
          if (add_wrong_cmd_crc) begin
            cmdOut <= 0;
            crcCnt <= crcCnt + 1;
          end else begin
            cmdOut <= crcOut[6-crcCnt];
            crcCnt <= crcCnt + 1;
            if (responseType == 3) cmdOut <= 1;
          end
        end
        if (cmdWrite == response_S - 1) cmdOut <= 1;

      end
    endcase
  end

  integer outdly_cnt;

  always @(posedge sdClk) begin
    case (dataState)
      DATA_IDLE: begin
        oeDat <= 0;

        crcDat_rst <= 1;
        crcDat_en  <= 0;
        crcDat_in  <= 0;

      end

      READ_WAITS: begin
        oeDat <= 0;
        crcDat_rst <= 0;
        crcDat_en <= 1;
        crcDat_in <= 0;
        crc_c <= 15;  //
        crc_ok <= 1;
      end
      READ_DATA: begin
        InbuffStatus <= 1;
        if (transf_cnt < bitBlockRec) begin
          if (wptr) Inbuff[block_cnt][3:0] <= dat;
          else Inbuff[block_cnt][7:4] <= dat;

          if (!add_wrong_data_crc) crcDat_in <= dat;
          else crcDat_in <= 4'b1010;

          crc_ok <= 1;
          transf_cnt <= transf_cnt + 1;
          if (wptr) block_cnt <= block_cnt + 1;
          wptr <= ~wptr;

        end else if (transf_cnt <= (bitBlockRec + `BIT_CRC_CYCLE - 1)) begin
          transf_cnt <= transf_cnt + 1;
          crcDat_en  <= 0;
          last_din   <= dat;

          if (transf_cnt > bitBlockRec) begin
            crc_c <= crc_c - 1;

            if (crcDat_out[0][crc_c] != last_din[0]) crc_ok <= 0;
            if (crcDat_out[1][crc_c] != last_din[1]) crc_ok <= 0;
            if (crcDat_out[2][crc_c] != last_din[2]) crc_ok <= 0;
            if (crcDat_out[3][crc_c] != last_din[3]) crc_ok <= 0;
          end
        end
      end
      WRITE_FLASH: begin
        oeDat <= 1;
        block_cnt <= 0;
        wptr <= 0;
        transf_cnt <= 0;
        crcDat_rst <= 1;
        crcDat_en <= 0;
        crcDat_in <= 0;
      end

    endcase

  end

  reg data_send_index;
  reg [2:0] data_send_bit_index;
  integer write_out_index;
  always @(negedge sdClk) begin
    case (dataState)
      DATA_IDLE: begin
        write_out_index <= 0;
        transf_cnt <= 0;
        data_send_index <= 0;
        data_send_bit_index <= 3'd7;
        outdly_cnt <= 0;
        flash_write_cnt <= 0;
      end

      WRITE_DATA: begin
        oeDat <= 1;
        outdly_cnt <= outdly_cnt + 1;

        if (outdly_cnt > `DLY_TO_OUTP) begin
          transf_cnt <= transf_cnt + 1;
          crcDat_en  <= 1;
          crcDat_rst <= 0;

        end else begin
          crcDat_en <= 0;
          crcDat_rst <= 1;
          crc_c <= 16;
        end
        if (transf_cnt == 0) begin
          oeDat <= 0;
        end

        // ACMD51/SCR and ACMD13/SD_STATUS can be requested while the card is
        // still in 1-bit mode.  Linux does this for ACMD13 before switching the
        // card to 4-bit mode.  The original OpenCores transmit path always
        // emits 4 data lanes, which corrupts 1-bit ADTC reads.
        if ((doingACMD51 || doingACMD13) && (BusWidth != 3'd4)) begin
          if (transf_cnt == 1) begin
            // Start bit on DAT0 only; DAT[3:1] stay high/idle.
            datOut <= 4'b1110;
            crcDat_en <= 0;
            crcDat_rst <= 0;
            crc_c <= 16;
            write_out_index <= 0;
            data_send_bit_index <= 3'd7;
          end else if ((transf_cnt >= 2) && (transf_cnt <= bitBlockRec + 1)) begin
            // Send the selected register MSB-first on DAT0.
            datOut <= {3'b111, read_data_bit(write_out_index, data_send_bit_index)};
            crcDat_in <= {3'b000, read_data_bit(write_out_index, data_send_bit_index)};
            crcDat_en <= 1;
            crcDat_rst <= 0;

            if (data_send_bit_index == 3'd0) begin
              data_send_bit_index <= 3'd7;
              write_out_index <= write_out_index + 1;
            end else begin
              data_send_bit_index <= data_send_bit_index - 1;
            end
          end else if (transf_cnt > bitBlockRec + 1 & crc_c != 0) begin
            // CRC16 for the active 1-bit lane only. DAT[3:1] remain high.
            crcDat_en <= 0;
            crcDat_rst <= 0;
            crc_c <= crc_c - 1;
            if (crc_c <= 16) begin
              datOut <= {3'b111, crcDat_out[0][crc_c-1]};
            end
          end else if (transf_cnt == bitBlock - 2) begin
            datOut <= 4'b1111;
          end else if ((transf_cnt != 0) && (crc_c == 0)) begin
            oeDat <= 0;
            datOut <= 4'b1111;
            CardStatus[12:9] <= `TRAN;
          end
        end else begin
          if (transf_cnt == 1) begin
            last_din  <= read_data_nibble(write_out_index, 1'b1);
            crcDat_in <= read_data_nibble(write_out_index, 1'b1);

            datOut <= 0;
            data_send_index <= 1;
          end else if ((transf_cnt >= 2) && (transf_cnt <= bitBlockRec + 1)) begin
            data_send_index <= ~data_send_index;
            if (!data_send_index) begin
              last_din  <= read_data_nibble(write_out_index, 1'b1);
              crcDat_in <= read_data_nibble(write_out_index, 1'b1);
            end else begin
              last_din <= read_data_nibble(write_out_index, 1'b0);
              if (!add_wrong_data_crc) crcDat_in <= read_data_nibble(write_out_index, 1'b0);
              else crcDat_in <= 4'b1010;

              write_out_index <= write_out_index + 1;
            end

            datOut <= last_din;

            if (transf_cnt > bitBlockRec) begin
              crcDat_en <= 0;
            end

          end else if (transf_cnt > bitBlockRec + 1 & crc_c != 0) begin
            datOut <= last_din;
            crcDat_en <= 0;
            crc_c <= crc_c - 1;
            if (crc_c <= 16) begin
              datOut[0] <= crcDat_out[0][crc_c-1];
              datOut[1] <= crcDat_out[1][crc_c-1];
              datOut[2] <= crcDat_out[2][crc_c-1];
              datOut[3] <= crcDat_out[3][crc_c-1];
            end
          end else if (transf_cnt == bitBlock - 2) begin
            datOut <= 4'b1111;
            BlockAddr += 512;
          end else if ((transf_cnt != 0) && (crc_c == 0)) begin
            oeDat <= 0;
            CardStatus[12:9] <= `TRAN;
          end
        end
      end

      WRITE_FLASH: begin
        flash_write_cnt <= flash_write_cnt + 1;
        CardStatus[12:9] <= `PRG;
        datOut[0] <= 0;
        datOut[1] <= 1;
        datOut[2] <= 1;
        datOut[3] <= 1;

        if (flash_write_cnt == 0) datOut <= 1;
        else if (flash_write_cnt == 1) datOut[0] <= 1;
        else if (flash_write_cnt == 2) datOut[0] <= 0;

        else if ((flash_write_cnt > 2) && (flash_write_cnt < 7)) begin
          if (crc_ok) datOut[0] <= okcrctoken[6-flash_write_cnt];
          else datOut[0] <= invalidcrctoken[6-flash_write_cnt];
        end else if ((flash_write_cnt >= 7) && (flash_write_cnt < 264)) begin
          datOut[0] <= 0;

          flash_blockwrite_cnt <= flash_blockwrite_cnt + 2;
          write_flash_byte(BlockAddr + flash_blockwrite_cnt, Inbuff[flash_blockwrite_cnt]);
          write_flash_byte(BlockAddr + flash_blockwrite_cnt + 1, Inbuff[flash_blockwrite_cnt+1]);
        end else begin
          if (flash_write_cnt == 264) BlockAddr += 512;

          datOut <= 1;
          InbuffStatus <= 0;
          CardStatus[12:9] <= `TRAN;
        end
      end
    endcase
  end

  integer sdModel_file_desc;

  initial begin
    sdModel_file_desc = $fopen("sim/verilator/logs/sd_model.log");
    if (sdModel_file_desc < 2)
      sdModel_file_desc = $fopen("sd_model.log");
    if (sdModel_file_desc < 2)
      sdModel_file_desc = $fopen("/tmp/sd_model.log");
    if (sdModel_file_desc < 2)
      $display("*W Could not open sd_model.log; continuing without file logging.");
  end

  task ResetCard;  //  MAC registers
    begin
      add_wrong_data_crc <= 0;
      add_wrong_cmd_indx <= 0;
      add_wrong_cmd_crc <= 0;
      cardIdentificationState <= 1;
      state <= IDLE;
      dataState <= DATA_IDLE;
      Busy <= 0;
      oeCmd <= 0;
      crcCnt <= 0;
`ifdef SD_MODEL_INITIALIZED
    CardTransferActive <= 1;
`else
    CardTransferActive <= 0;
`endif
      qCmd <= 1;
      oeDat <= 0;
      cmdOut <= 0;
      cmdWrite <= 0;
      startUppCnt <= 0;
      InbuffStatus <= 0;
      datOut <= 4'hf;
      inCmd <= 0;
      BusWidth <= 1;
      responseType = 0;
      crcIn <= 0;
      response_S <= 0;
      crcEn <= 0;
      crcRst <= 0;
      cmdRead <= 0;
      ValidCmd <= 0;
      inValidCmd = 0;
      appendCrc <= 0;
      RCA <= `RCASTART;
      OCR <= `OCRSTART;
      CardStatus <= `STATUSSTART;
      CID <= `CIDSTART;
      CSD <= `CSDSTART;
      response_CMD <= 0;
      outDelayCnt <= 0;
      crcDat_rst <= 1;
      crcDat_en <= 0;
      crcDat_in <= 0;
      transf_cnt <= 0;
      BlockAddr <= 0;
      block_cnt <= 0;
      wptr <= 0;
      transf_cnt <= 0;
      crcDat_rst <= 1;
      crcDat_en <= 0;
      crcDat_in <= 0;
      flash_write_cnt <= 0;
      flash_blockwrite_cnt <= 0;
    end
  endtask
endmodule
