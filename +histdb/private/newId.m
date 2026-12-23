function id = newId()
%NEWID A random (version 4) uuid, lowercase, from Java's secure generator.
%   Where Java is not there (matlab -nojvm, a thread-based worker), from a
%   private random stream (uuidWithoutJava).
try
    id = lower(string(java.util.UUID.randomUUID().toString()));
catch
    id = uuidWithoutJava();
end
end
