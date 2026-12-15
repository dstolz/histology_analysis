function w = whoHere()
%WHOHERE Who the lab database client is set up for on this computer: db_username, person_id, person_email.
%   "" each without the client, or when nobody is set up. Never an error.
w = struct("db_username", "", "person_id", "", "person_email", "");
try
    if histdb.available()
        s = labclient.Settings.load();
        w.db_username = string(s.Username);
        w.person_id = string(s.PersonId);
        w.person_email = string(s.PersonEmail);
    end
catch
end
end
