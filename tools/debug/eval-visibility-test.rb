def show(label, m) = puts("#{label}: #{m} public? #{Object.public_method_defined?(m)} private? #{Object.private_method_defined?(m)}")
eval("def zz1; end", nil, "a");                          show("Kernel#eval     ", :zz1)
RubyVM::InstructionSequence.compile("def zz2; end", "b", "b", 1).eval; show("ISeq#eval       ", :zz2)
eval("public\ndef zz3; end", nil, "c");                  show("eval +public    ", :zz3)
RubyVM::InstructionSequence.compile("public\ndef zz4; end", "d", "d", 1).eval; show("ISeq +public    ", :zz4)
# does a script's top-level visibility leak into the next script?
RubyVM::InstructionSequence.compile("public", "e", "e", 1).eval
RubyVM::InstructionSequence.compile("def zz5; end", "f", "f", 1).eval; show("ISeq after public", :zz5)
eval("public", nil, "g"); eval("def zz6; end", nil, "h");  show("eval after public", :zz6)
