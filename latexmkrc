# https://mirror.ctan.org/support/latexmk/example_rcfiles/xelatex_latexmkrc
$pdf_mode = 5;
$dvi_mode = 0;
$postscript_mode = 0;

# 明确 *.bbl 由其它文件生成，可被删除。（latexmk 未能从 *.fls 检测）
$bibtex_use = 2;

# 启用 SyncTeX，并添加非交互与文件行号错误格式供 LaTeX Workshop 解析
$xelatex = "xelatex -synctex=1 -interaction=nonstopmode -file-line-error %O %S";

# 使用快速压缩 (-z 1) 避免每次编 PDF 时高强度重压缩 PNG（终稿可用 -z 9）
$xdvipdfmx = "xdvipdfmx -z 1 -E -o %D %O %S";
