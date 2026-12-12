
const devDb = db.getSiblingDB("career_canvas_dev");

printjson({
    database: "career_canvas_dev",
    users: devDb.getUsers()
});
