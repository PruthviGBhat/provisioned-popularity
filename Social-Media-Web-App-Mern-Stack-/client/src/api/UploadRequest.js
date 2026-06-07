import axios from 'axios';
const API = axios.create({ baseURL: 'https://dhc69gus6jcrf.cloudfront.net' });
export const uploadImage = (data) => API.post('/upload/', data);
export const uploadPost = (data) => API.post('/post', data);