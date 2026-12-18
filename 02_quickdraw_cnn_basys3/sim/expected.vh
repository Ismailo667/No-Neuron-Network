// Outputs of the trained model for the 5 embedded doodles (testbench reference).
function [2:0] exp_class(input [2:0] j);
    case (j)
        3'd0: exp_class = 3'd0;
        3'd1: exp_class = 3'd1;
        3'd2: exp_class = 3'd2;
        3'd3: exp_class = 3'd3;
        3'd4: exp_class = 3'd4;
        default: exp_class = 3'd0;
    endcase
endfunction
function [79:0] exp_scores(input [2:0] j);
    case (j)
        3'd0: exp_scores = 80'h00ee00cb00d200cc01b7;
        3'd1: exp_scores = 80'h00c600d401060178010d;
        3'd2: exp_scores = 80'h010b00db017800bb00e1;
        3'd3: exp_scores = 80'h0150016400d100e000ee;
        3'd4: exp_scores = 80'h01a300ea00ef00d000df;
        default: exp_scores = 80'd0;
    endcase
endfunction
