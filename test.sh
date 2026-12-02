#!/bin/bash

case "$1" in 
	--quit)
		nvim -u NORC --cmd "set rtp+=$PWD" -c "doautocmd VimEnter" -c "lua vim.defer_fn(function() vim.cmd('qa') end, 1000)"
	
	;;
	*)
		nvim -u NORC --cmd "set rtp+=$PWD" "$@"
	;;
esac
